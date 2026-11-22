import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'sync_service.dart';
import 'sync_settings.dart';

/// 阿里云盘 / 百度网盘快照同步客户端。
///
/// 两家网盘都没有标准 WebDAV/S3，走各自的开放平台 API：
/// - 阿里云盘：open.alipan.com（OAuth refresh_token 换新 access_token + openFile 系列）
/// - 百度网盘：pan.baidu.com/union（xpan 三段式上传 + filemetas 下载）
///
/// 凭据来源：用户在开放平台创建应用后，把刷新令牌粘贴进同步页；
/// 客户端自动换取/轮换访问令牌，新 refresh_token 通过 [onTokensChanged] 通知持久化。
/// 不填刷新令牌时可直接把短期 access_token 粘贴到 apiKey 使用。

const String kPanMissingToken = 'pan_missing_token';
const String kPanTokenInvalid = 'pan_token_invalid';
const String kPanHttp = 'pan_http';
const String kPanInvalidResponse = 'pan_invalid_response';

Future<http.Response> _panSend(http.Client client, http.BaseRequest request) async {
  final streamed = await client
      .send(request)
      .timeout(
        const Duration(seconds: 30),
        onTimeout: () => throw const SyncException('network_timeout'),
      );
  return http.Response.fromStream(streamed);
}

Map<String, dynamic> _decodeJson(http.Response response, String tag) {
  try {
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is Map<String, dynamic>) return decoded;
  } catch (_) {
    throw SyncException('$tag:$kPanInvalidResponse');
  }
  throw SyncException('$tag:$kPanInvalidResponse');
}

/// 从 remotePath 解析出目录段与文件名。
/// `ledger-in-hand/backup.json` → 目录 `ledger-in-hand`，文件名 `backup.json`。
(String dir, String name) splitRemotePath(String remotePath) {
  var path = remotePath.trim().replaceAll(RegExp(r'^/+|/+$'), '');
  if (path.isEmpty) path = 'ledger-in-hand/backup.json';
  final slash = path.lastIndexOf('/');
  if (slash < 0) return ('', path);
  return (path.substring(0, slash), path.substring(slash + 1));
}

// ---------------------------------------------------------------------------
// 阿里云盘
// ---------------------------------------------------------------------------

class AliyunPanSyncClient implements SyncRemoteClient {
  static const _base = 'https://open.alipan.com';

  final SyncSettings settings;
  final http.Client client;
  final Future<void> Function()? onTokensChanged;

  String? _accessToken;
  String? _driveId;

  AliyunPanSyncClient(this.settings, this.client, {this.onTokensChanged});

  Future<void> _refreshAccessToken() async {
    final refreshToken = settings.refreshToken.trim();
    final appId = settings.appId.trim();
    final appSecret = settings.appSecret.trim();
    if (refreshToken.isEmpty || appId.isEmpty || appSecret.isEmpty) {
      // 没有完整刷新凭据时，直接使用用户粘贴的短期访问令牌。
      if (settings.apiKey.trim().isEmpty) {
        throw const SyncException(kPanMissingToken);
      }
      _accessToken = settings.apiKey.trim();
      return;
    }
    final response = await _panSend(
      client,
      http.Request(
        'POST',
        Uri.parse('$_base/oauth/access_token'),
      )
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode({
          'client_id': appId,
          'client_secret': appSecret,
          'grant_type': 'refresh_token',
          'refresh_token': refreshToken,
        }),
    );
    if (response.statusCode == 400) {
      throw const SyncException(kPanTokenInvalid);
    }
    if (response.statusCode != 200) {
      throw SyncException('$kPanHttp:aliyunpan_${response.statusCode}');
    }
    final json = _decodeJson(response, 'aliyunpan');
    final token = json['access_token'] as String?;
    if (token == null || token.isEmpty) {
      throw SyncException('aliyunpan:$kPanInvalidResponse');
    }
    _accessToken = token;
    final rotated = json['refresh_token'] as String?;
    if (rotated != null && rotated.isNotEmpty && rotated != refreshToken) {
      settings.refreshToken = rotated;
      await onTokensChanged?.call();
    }
  }

  Future<String> _token() async {
    final cached = _accessToken;
    if (cached != null) return cached;
    await _refreshAccessToken();
    return _accessToken!;
  }

  Future<String> _driveId_() async {
    final cached = _driveId ?? (settings.driveId.trim().isEmpty
        ? null
        : settings.driveId.trim());
    if (cached != null) {
      _driveId = cached;
      return cached;
    }
    final response = await _panSend(
      client,
      http.Request(
        'POST',
        Uri.parse('$_base/adrive/v1.0/user/getDriveInfo'),
      )
        ..headers.addAll(_headers(await _token()))
        ..body = '{}',
    );
    if (response.statusCode == 401) {
      throw const SyncException(kPanTokenInvalid);
    }
    if (response.statusCode != 200) {
      throw SyncException('$kPanHttp:aliyunpan_${response.statusCode}');
    }
    final json = _decodeJson(response, 'aliyunpan');
    final driveId =
        (json['default_drive_id'] ?? json['resource_drive_id']) as String?;
    if (driveId == null || driveId.isEmpty) {
      throw SyncException('aliyunpan:$kPanInvalidResponse');
    }
    _driveId = driveId;
    settings.driveId = driveId;
    await onTokensChanged?.call();
    return driveId;
  }

  Map<String, String> _headers(String token) => {
    'Authorization': 'Bearer $token',
    'Content-Type': 'application/json',
  };

  /// 发送 openFile JSON 请求；401 时刷新令牌重试一次。
  Future<http.Response> _post(String path, Map<String, dynamic> body) async {
    var token = await _token();
    var response = await _panSend(
      client,
      http.Request('POST', Uri.parse('$_base$path'))
        ..headers.addAll(_headers(token))
        ..body = jsonEncode(body),
    );
    if (response.statusCode == 401) {
      _accessToken = null;
      await _refreshAccessToken();
      token = _accessToken!;
      response = await _panSend(
        client,
        http.Request('POST', Uri.parse('$_base$path'))
          ..headers.addAll(_headers(token))
          ..body = jsonEncode(body),
      );
    }
    return response;
  }

  /// 确保目录存在（逐级创建），返回最深一级的 parent_file_id。
  Future<String> _ensureFolderId(String driveId, String dir) async {
    var parent = 'root';
    if (dir.isEmpty) return parent;
    for (final segment in dir.split('/')) {
      if (segment.isEmpty) continue;
      final found = await _findChild(driveId, parent, segment);
      if (found != null) {
        parent = found;
        continue;
      }
      final response = await _post('/adrive/v1.0/openFile/create', {
        'drive_id': driveId,
        'parent_file_id': parent,
        'name': segment,
        'type': 'folder',
        'check_name_mode': 'refuse',
      });
      if (response.statusCode != 200) {
        throw SyncException('$kPanHttp:aliyunpan_${response.statusCode}');
      }
      final json = _decodeJson(response, 'aliyunpan');
      final id = json['file_id'] as String?;
      if (id == null || id.isEmpty) {
        throw SyncException('aliyunpan:$kPanInvalidResponse');
      }
      parent = id;
    }
    return parent;
  }

  Future<String?> _findChild(
    String driveId,
    String parentId,
    String name,
  ) async {
    final response = await _post('/adrive/v1.0/openFile/list', {
      'drive_id': driveId,
      'parent_file_id': parentId,
      'limit': 100,
      'marker': '',
    });
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw SyncException('$kPanHttp:aliyunpan_${response.statusCode}');
    }
    final json = _decodeJson(response, 'aliyunpan');
    final items = json['items'] as List?;
    for (final item in items ?? []) {
      if (item is Map<String, dynamic> && item['name'] == name) {
        return item['file_id'] as String?;
      }
    }
    return null;
  }

  @override
  Future<void> upload(String body) async {
    final driveId = await _driveId_();
    final (dir, name) = splitRemotePath(settings.remotePath);
    final parentId = await _ensureFolderId(driveId, dir);

    // 覆盖语义：同名文件先丢进回收站，再上传新版本。
    final existing = await _findChild(driveId, parentId, name);
    if (existing != null) {
      await _post('/adrive/v1.0/openFile/recyclebin/trash', {
        'drive_id': driveId,
        'file_ids': [existing],
      });
    }

    final bytes = utf8.encode(body);
    final createResponse = await _post('/adrive/v1.0/openFile/create', {
      'drive_id': driveId,
      'parent_file_id': parentId,
      'name': name,
      'type': 'file',
      'size': bytes.length,
      'part_info_list': [
        {'part_number': 1},
      ],
    });
    if (createResponse.statusCode != 200) {
      throw SyncException(
        '$kPanHttp:aliyunpan_create_${createResponse.statusCode}',
      );
    }
    final created = _decodeJson(createResponse, 'aliyunpan');
    final fileId = created['file_id'] as String?;
    final uploadId = created['upload_id'] as String?;
    final parts = created['part_info_list'] as List?;
    final uploadUrl = parts is List && parts.isNotEmpty
        ? (parts.first as Map<String, dynamic>)['upload_url'] as String?
        : null;
    if (fileId == null || uploadUrl == null) {
      throw SyncException('aliyunpan:$kPanInvalidResponse');
    }

    final put = await _panSend(
      client,
      http.Request('PUT', Uri.parse(uploadUrl))..bodyBytes = bytes,
    );
    if (put.statusCode < 200 || put.statusCode >= 300) {
      throw SyncException('$kPanHttp:aliyunpan_put_${put.statusCode}');
    }

    final completeResponse = await _post('/adrive/v1.0/openFile/complete', {
      'drive_id': driveId,
      'file_id': fileId,
      'upload_id': ?uploadId,
    });
    if (completeResponse.statusCode != 200 &&
        completeResponse.statusCode != 201) {
      throw SyncException(
        '$kPanHttp:aliyunpan_complete_${completeResponse.statusCode}',
      );
    }
  }

  @override
  Future<RemoteSnapshot?> download() async {
    final driveId = await _driveId_();
    final (dir, name) = splitRemotePath(settings.remotePath);
    final parentId = await _ensureFolderId(driveId, dir);
    final fileId = await _findChild(driveId, parentId, name);
    if (fileId == null) return null;

    final urlResponse = await _post('/adrive/v1.0/openFile/get_download_url', {
      'drive_id': driveId,
      'file_id': fileId,
    });
    if (urlResponse.statusCode != 200) {
      throw SyncException(
        '$kPanHttp:aliyunpan_url_${urlResponse.statusCode}',
      );
    }
    final urlJson = _decodeJson(urlResponse, 'aliyunpan');
    final url = urlJson['url'] as String?;
    if (url == null || url.isEmpty) {
      throw SyncException('aliyunpan:$kPanInvalidResponse');
    }
    final response = await _panSend(
      client,
      http.Request('GET', Uri.parse(url)),
    );
    if (response.statusCode != 200) {
      throw SyncException('$kPanHttp:aliyunpan_get_${response.statusCode}');
    }
    return RemoteSnapshot(utf8.decode(response.bodyBytes));
  }
}

// ---------------------------------------------------------------------------
// 百度网盘
// ---------------------------------------------------------------------------

class BaiduPanSyncClient implements SyncRemoteClient {
  static const _ua = 'ledger_in_hand/1.1';

  final SyncSettings settings;
  final http.Client client;
  final Future<void> Function()? onTokensChanged;

  String? _accessToken;

  BaiduPanSyncClient(this.settings, this.client, {this.onTokensChanged});

  /// 目标路径：第三方应用只能写 /apps/ 目录；用户没写时自动补全。
  String get _remotePath {
    final raw = settings.remotePath.trim();
    if (raw.isEmpty) return '/apps/ledger_in_hand/backup.json';
    final stripped = raw.replaceAll(RegExp(r'^/+'), '');
    if (stripped.startsWith('apps/')) return '/$stripped';
    return '/apps/ledger_in_hand/$stripped';
  }

  String get _parentDir {
    final path = _remotePath;
    final slash = path.lastIndexOf('/');
    return path.substring(0, slash).isEmpty
        ? '/'
        : path.substring(0, slash);
  }

  Future<void> _refreshAccessToken() async {
    final refreshToken = settings.refreshToken.trim();
    if (refreshToken.isEmpty) {
      if (settings.apiKey.trim().isEmpty) {
        throw const SyncException(kPanMissingToken);
      }
      _accessToken = settings.apiKey.trim();
      return;
    }
    final uri = Uri.parse('https://openapi.baidu.com/oauth/2.0/token')
        .replace(queryParameters: {
      'grant_type': 'refresh_token',
      'refresh_token': refreshToken,
      if (settings.appId.trim().isNotEmpty) 'client_id': settings.appId.trim(),
      if (settings.appSecret.trim().isNotEmpty)
        'client_secret': settings.appSecret.trim(),
    });
    final response = await _panSend(client, http.Request('GET', uri));
    if (response.statusCode == 400 || response.statusCode == 401) {
      throw const SyncException(kPanTokenInvalid);
    }
    if (response.statusCode != 200) {
      throw SyncException('$kPanHttp:baidupan_${response.statusCode}');
    }
    final json = _decodeJson(response, 'baidupan');
    final token = json['access_token'] as String?;
    if (token == null || token.isEmpty) {
      throw SyncException('baidupan:$kPanInvalidResponse');
    }
    _accessToken = token;
    final rotated = json['refresh_token'] as String?;
    if (rotated != null && rotated.isNotEmpty && rotated != refreshToken) {
      settings.refreshToken = rotated;
      await onTokensChanged?.call();
    }
  }

  Future<String> _token() async {
    final cached = _accessToken;
    if (cached != null) return cached;
    await _refreshAccessToken();
    return _accessToken!;
  }

  /// xpan 接口访问；401/406 时刷新令牌重试一次。
  Future<http.Response> _api(
    Uri uri, {
    Map<String, String>? headers,
    String? body,
    String contentType = 'application/x-www-form-urlencoded',
  }) async {
    var token = await _token();
    Future<http.Response> send(String t) {
      final withToken = uri.replace(
        queryParameters: {...uri.queryParameters, 'access_token': t},
      );
      final request = http.Request('POST', withToken)
        ..headers['User-Agent'] = _ua
        ..headers['Content-Type'] = contentType;
      if (headers != null) request.headers.addAll(headers);
      if (body != null) request.body = body;
      return _panSend(client, request);
    }

    var response = await send(token);
    if (response.statusCode == 401 || response.statusCode == 406) {
      _accessToken = null;
      await _refreshAccessToken();
      response = await send(_accessToken!);
    }
    return response;
  }

  @override
  Future<void> upload(String body) async {
    final bytes = utf8.encode(body);
    final md5Hex = md5.convert(bytes).toString();
    final path = _remotePath;

    // 1) 预上传（rtype=2 覆盖同名文件）
    final precreate = await _api(
      Uri.parse('https://pan.baidu.com/rest/2.0/xpan/file?method=precreate'),
      body: [
        'path=$path',
        'size=${bytes.length}',
        'isdir=0',
        'autoinit=1',
        'rtype=2',
        'block_list=${Uri.encodeComponent(jsonEncode([md5Hex]))}',
      ].join('&'),
    );
    if (precreate.statusCode != 200) {
      throw SyncException('$kPanHttp:baidupan_pre_${precreate.statusCode}');
    }
    final preJson = _decodeJson(precreate, 'baidupan');
    final uploadId = preJson['uploadid'] as String?;
    if (uploadId == null || uploadId.isEmpty) {
      throw SyncException('baidupan:$kPanInvalidResponse');
    }

    // 2) 分片上传（单分片，账本快照一般 <4MB）
    final uploadUri = Uri.parse(
      'https://d.pcs.baidu.com/rest/2.0/pcs/superfile2',
    ).replace(queryParameters: {
      'method': 'upload',
      'type': 'object',
      'path': path,
      'uploadid': uploadId,
      'partseq': '0',
    });
    final uploadRequest = http.MultipartRequest('POST', uploadUri)
      ..headers['User-Agent'] = _ua
      ..fields['access_token'] = await _token()
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: splitRemotePath(settings.remotePath).$2,
        ),
      );
    final uploaded = await _panSend(client, uploadRequest);
    if (uploaded.statusCode != 200) {
      throw SyncException('$kPanHttp:baidupan_up_${uploaded.statusCode}');
    }

    // 3) 创建文件（合并分片，完成上传）
    final create = await _api(
      Uri.parse('https://pan.baidu.com/rest/2.0/xpan/file?method=create'),
      body: [
        'path=$path',
        'size=${bytes.length}',
        'isdir=0',
        'rtype=2',
        'uploadid=$uploadId',
        'block_list=${Uri.encodeComponent(jsonEncode([md5Hex]))}',
      ].join('&'),
    );
    if (create.statusCode != 200) {
      throw SyncException('$kPanHttp:baidupan_create_${create.statusCode}');
    }
    final createJson = _decodeJson(create, 'baidupan');
    if (createJson['fs_id'] == null) {
      throw SyncException('baidupan:$kPanInvalidResponse');
    }
  }

  @override
  Future<RemoteSnapshot?> download() async {
    final path = _remotePath;
    // 1) 目录列表找 fs_id
    final listUri = Uri.parse('https://pan.baidu.com/rest/2.0/xpan/file')
        .replace(queryParameters: {
      'method': 'filelist',
      'dir': _parentDir,
      'web': '1',
      'limit': '1000',
    });
    final token = await _token();
    final listRequest = http.Request('GET', listUri.replace(
      queryParameters: {...listUri.queryParameters, 'access_token': token},
    ))
      ..headers['User-Agent'] = _ua;
    final listResponse = await _panSend(client, listRequest);
    if (listResponse.statusCode != 200) {
      throw SyncException('$kPanHttp:baidupan_list_${listResponse.statusCode}');
    }
    final listJson = _decodeJson(listResponse, 'baidupan');
    String? fsId;
    for (final entry in (listJson['list'] as List?) ?? []) {
      if (entry is Map<String, dynamic> && entry['path'] == path) {
        fsId = entry['fs_id']?.toString();
        break;
      }
    }
    if (fsId == null || fsId.isEmpty) return null;

    // 2) 取 dlink（需要 dlink=1）
    final metaUri = Uri.parse('https://pan.baidu.com/rest/2.0/xpan/file')
        .replace(queryParameters: {
      'method': 'filemetas',
      'fsids': '[$fsId]',
      'dlink': '1',
      'web': '1',
    });
    final metaResponse = await _api(metaUri);
    if (metaResponse.statusCode != 200) {
      throw SyncException('$kPanHttp:baidupan_meta_${metaResponse.statusCode}');
    }
    final metaJson = _decodeJson(metaResponse, 'baidupan');
    String? dlink;
    for (final entry in (metaJson['list'] as List?) ?? []) {
      if (entry is Map<String, dynamic>) {
        dlink = entry['dlink'] as String?;
        break;
      }
    }
    if (dlink == null || dlink.isEmpty) {
      throw SyncException('baidupan:$kPanInvalidResponse');
    }

    // 3) dlink 下载（需带 UA）
    final downloadUri = Uri.parse(
      dlink.contains('?')
          ? '$dlink&access_token=${await _token()}'
          : '$dlink?access_token=${await _token()}',
    );
    final response = await _panSend(
      client,
      http.Request('GET', downloadUri)..headers['User-Agent'] = _ua,
    );
    if (response.statusCode != 200) {
      throw SyncException('$kPanHttp:baidupan_get_${response.statusCode}');
    }
    return RemoteSnapshot(utf8.decode(response.bodyBytes));
  }
}
