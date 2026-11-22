class SyncSettings {
  String provider; // webdav / s3 / supabase / ledgerCloud / icloud / aliyunpan / baidupan
  String endpoint;
  String username;
  String password;
  String apiKey;
  String accessKey;
  String secretKey;
  String bucket;
  String region;
  String remotePath;
  String deviceId;
  bool encryptSnapshot;
  String encryptionPassword;
  String? lastSyncAt;
  String? lastRemoteUpdatedAt;

  /// 网盘同步（阿里云盘 / 百度网盘）凭据：
  /// appId/appSecret 是开放平台应用凭据；refreshToken 用于自动换新访问令牌；
  /// apiKey 可直接粘贴访问令牌（过期前有效，不填刷新令牌时使用）。
  String refreshToken;
  String appId;
  String appSecret;
  String driveId; // 阿里云盘 drive_id，上传时自动获取缓存

  /// 增量同步状态：服务端游标、基线快照与逐记录时间戳。
  int lastChangeSeq;
  String? syncBaseline;
  Map<String, String> recordClocks;

  SyncSettings({
    this.provider = 'webdav',
    this.endpoint = '',
    this.username = '',
    this.password = '',
    this.apiKey = '',
    this.accessKey = '',
    this.secretKey = '',
    this.bucket = '',
    this.region = 'auto',
    this.remotePath = 'ledger-in-hand/backup.json',
    this.deviceId = '',
    this.encryptSnapshot = false,
    this.encryptionPassword = '',
    this.lastSyncAt,
    this.lastRemoteUpdatedAt,
    this.refreshToken = '',
    this.appId = '',
    this.appSecret = '',
    this.driveId = '',
    this.lastChangeSeq = 0,
    this.syncBaseline,
    Map<String, String>? recordClocks,
  }) : recordClocks = recordClocks ?? <String, String>{};

  bool get isSupported =>
      provider == 'webdav' ||
      provider == 's3' ||
      provider == 'supabase' ||
      provider == 'ledgerCloud' ||
      provider == 'icloud' ||
      provider == 'aliyunpan' ||
      provider == 'baidupan';

  DateTime? get lastSyncTime => DateTime.tryParse(lastSyncAt ?? '');
  DateTime? get lastRemoteTime => DateTime.tryParse(lastRemoteUpdatedAt ?? '');

  Map<String, dynamic> toJson() => {
    'provider': provider,
    'endpoint': endpoint,
    'username': username,
    'password': password,
    'apiKey': apiKey,
    'accessKey': accessKey,
    'secretKey': secretKey,
    'bucket': bucket,
    'region': region,
    'remotePath': remotePath,
    'deviceId': deviceId,
    'encryptSnapshot': encryptSnapshot,
    'encryptionPassword': encryptionPassword,
    'lastSyncAt': lastSyncAt,
    'lastRemoteUpdatedAt': lastRemoteUpdatedAt,
    'refreshToken': refreshToken,
    'appId': appId,
    'appSecret': appSecret,
    'driveId': driveId,
    'lastChangeSeq': lastChangeSeq,
    'syncBaseline': syncBaseline,
    'recordClocks': recordClocks,
  };

  factory SyncSettings.fromJson(Map<String, dynamic> j) => SyncSettings(
    provider: j['provider'] as String? ?? 'webdav',
    endpoint: j['endpoint'] as String? ?? '',
    username: j['username'] as String? ?? '',
    password: j['password'] as String? ?? '',
    apiKey: j['apiKey'] as String? ?? '',
    accessKey: j['accessKey'] as String? ?? '',
    secretKey: j['secretKey'] as String? ?? '',
    bucket: j['bucket'] as String? ?? '',
    region: j['region'] as String? ?? 'auto',
    remotePath: j['remotePath'] as String? ?? 'ledger-in-hand/backup.json',
    deviceId: j['deviceId'] as String? ?? '',
    encryptSnapshot: j['encryptSnapshot'] as bool? ?? false,
    encryptionPassword: j['encryptionPassword'] as String? ?? '',
    lastSyncAt: j['lastSyncAt'] as String?,
    lastRemoteUpdatedAt: j['lastRemoteUpdatedAt'] as String?,
    refreshToken: j['refreshToken'] as String? ?? '',
    appId: j['appId'] as String? ?? '',
    appSecret: j['appSecret'] as String? ?? '',
    driveId: j['driveId'] as String? ?? '',
    lastChangeSeq: (j['lastChangeSeq'] as num?)?.toInt() ?? 0,
    syncBaseline: j['syncBaseline'] as String?,
    recordClocks: (j['recordClocks'] as Map?)?.map(
      (key, value) => MapEntry(key.toString(), value.toString()),
    ),
  );
}
