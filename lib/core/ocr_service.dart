import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'ai_service.dart';
import 'app_store.dart';
import 'l10n.dart';
import 'local_ocr_engine.dart';
import 'models.dart';
import 'ui_utils.dart';

class OcrImage {
  final String name;
  final Uint8List bytes;
  final String? path;

  const OcrImage({required this.name, required this.bytes, this.path});

  String get mimeType {
    final extension = name.split('.').last.toLowerCase();
    return switch (extension) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
  }
}

class OcrDraft {
  final double? amount;
  final String merchant;
  final DateTime? date;
  final TxnType type;
  final String? categoryId;
  final String rawText;
  final String cloudText;
  final bool usedLocal;
  final bool usedCloud;
  final String? warningKey;

  const OcrDraft({
    required this.amount,
    required this.merchant,
    required this.date,
    required this.type,
    required this.categoryId,
    required this.rawText,
    this.cloudText = '',
    this.usedLocal = false,
    this.usedCloud = false,
    this.warningKey,
  });
}

class OcrException implements Exception {
  final String message;
  const OcrException(this.message);

  @override
  String toString() => message;
}

class ReceiptParser {
  static final _actualAmount = RegExp(
    r'(?:实付(?:金额)?|实际支付|付款金额|支付金额|交易金额)\s*[:：]?\s*(?:人民币|rmb|cny)?\s*[¥￥$€£]?\s*(-?\d[\d,]*(?:\.\d{1,2})?)',
    caseSensitive: false,
  );
  static final _labelledAmount = RegExp(
    r'(?:订单金额|金额|总计|合计|total|amount)\s*[:：]?\s*(?:人民币|rmb|cny)?\s*[¥￥$€£]?\s*(-?\d[\d,]*(?:\.\d{1,2})?)',
    caseSensitive: false,
  );
  static final _currencyAmount = RegExp(
    r'[¥￥$€£]\s*(-?\d[\d,]*(?:\.\d{1,2})?)',
  );
  static final _unitAmount = RegExp(
    r'(-?\d[\d,]*(?:\.\d{1,2})?)\s*(?:元|块钱|rmb|cny)',
    caseSensitive: false,
  );
  static final _decimalAmount = RegExp(
    r'(?<![\d.])(-?\d[\d,]*\.\d{1,2})(?![\d.])',
  );
  static final _merchantLine = RegExp(
    r'^(?:收款方(?:全称|备注)?|商户全称|商户名称|商家名称|收款商户|付款给|支付给|商户|商家|merchant(?:\s+name)?|store)\s*[:：]?\s*(.+)$',
    caseSensitive: false,
  );

  static OcrDraft parse(
    String text,
    AppStore store,
    L10n l10n, {
    bool usedLocal = false,
    bool usedCloud = false,
  }) {
    final merchant = extractMerchant(text);
    // 分类直接检测，不走聊天意图（避免「转账」等聊天引导语吞掉账单分类）。
    final detected = AiService.detectCategoryId('$merchant\n$text', store);
    final income = RegExp(
      r'退款|奖金|报销|工资|收款到账|已到账|收入|refund|received|salary',
      caseSensitive: false,
    ).hasMatch(text);
    final type = income ? TxnType.income : TxnType.expense;
    final isRefund = RegExp(r'退款|refund', caseSensitive: false).hasMatch(text);
    final fallbackCategory = income ? 'cat_other_income' : 'cat_other';
    final categoryId = isRefund && store.categoryById('cat_refund') != null
        ? 'cat_refund'
        : store.categoryById(detected) == null
        ? fallbackCategory
        : detected;
    return OcrDraft(
      amount: extractAmount(text),
      merchant: merchant,
      date: parseDateLoose(text),
      type: type,
      categoryId: categoryId,
      rawText: text.trim(),
      usedLocal: usedLocal,
      usedCloud: usedCloud,
    );
  }

  static double? extractAmount(String text) {
    for (final pattern in [
      _actualAmount,
      _unitAmount,
      _labelledAmount,
      _currencyAmount,
    ]) {
      for (final match in pattern.allMatches(text)) {
        final value = _positiveAmount(match.group(1));
        if (value != null) return value;
      }
    }
    final withoutDates = text
        .replaceAll(RegExp(r'\d{4}[-/年]\d{1,2}[-/月]\d{1,2}日?'), ' ')
        .replaceAll(RegExp(r'\d{1,2}[:：]\d{2}(?::\d{2})?'), ' ');
    for (final match in _decimalAmount.allMatches(withoutDates)) {
      final value = _positiveAmount(match.group(1));
      if (value != null) return value;
    }
    return null;
  }

  static double? _positiveAmount(String? raw) {
    final value = double.tryParse(raw?.replaceAll(',', '') ?? '')?.abs();
    if (value == null || value <= 0 || value > 1000000000) return null;
    return value;
  }

  static String extractMerchant(String text) {
    for (final rawLine in text.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      final match = _merchantLine.firstMatch(line);
      final value = match?.group(1)?.trim();
      if (value != null && value.isNotEmpty) {
        return value.replaceAll(RegExp(r'\s+'), ' ');
      }
    }
    return '';
  }
}

class OcrService {
  static const cloudVisionModel = 'glm-4.5v';

  static Future<OcrDraft> recognize({
    required OcrImage image,
    required AppStore store,
    required L10n l10n,
  }) async {
    final canUseLocal = LocalOcrEngine.isSupported && image.path != null;
    final canUseCloud =
        store.settings.cloudAiEnabled &&
        store.settings.aiApiKey.trim().isNotEmpty;
    if (!canUseLocal && !canUseCloud) {
      throw OcrException(l10n.t('ocr_need_engine'));
    }

    String? localText;
    OcrDraft? cloudDraft;
    await Future.wait([
      if (canUseLocal)
        Future(() async {
          try {
            final text = await LocalOcrEngine.recognize(image.path!);
            if (text.isEmpty) throw const OcrException('empty');
            localText = text;
          } catch (_) {
            // 云端仍可使用；都失败时统一给出错误。
          }
        }),
      if (canUseCloud)
        Future(() async {
          try {
            cloudDraft = await recognizeCloud(
              image: image,
              store: store,
              l10n: l10n,
            );
          } catch (_) {
            // 本地结果仍可使用；都失败时统一给出错误。
          }
        }),
    ]);

    final localDraft = localText == null
        ? null
        : ReceiptParser.parse(localText!, store, l10n, usedLocal: true);
    if (localDraft == null && cloudDraft == null) {
      throw OcrException(l10n.t('ocr_recognize_failed'));
    }
    if (localDraft == null) return cloudDraft!;
    if (cloudDraft == null) {
      return ReceiptParser.parse(
        localDraft.rawText,
        store,
        l10n,
        usedLocal: true,
      );
    }
    return fuse(local: localDraft, cloud: cloudDraft!);
  }

  static OcrDraft fuse({required OcrDraft local, required OcrDraft cloud}) {
    return OcrDraft(
      amount: cloud.amount ?? local.amount,
      merchant: cloud.merchant.isNotEmpty ? cloud.merchant : local.merchant,
      date: cloud.date ?? local.date,
      type: cloud.type,
      categoryId: cloud.categoryId ?? local.categoryId,
      rawText: local.rawText,
      cloudText: cloud.rawText,
      usedLocal: true,
      usedCloud: true,
      warningKey: null,
    );
  }

  static Future<OcrDraft> recognizeCloud({
    required OcrImage image,
    required AppStore store,
    required L10n l10n,
    http.Client? client,
  }) async {
    if (store.settings.aiApiKey.trim().isEmpty) {
      throw OcrException(l10n.t('ai_need_key'));
    }
    final categories = store.data.categories
        .map(
          (c) => '${c.id}:${c.nameKey == null ? c.name : l10n.t(c.nameKey!)}',
        )
        .join(', ');
    final prompt =
        '''
你是账单截图 OCR 与记账信息提取器。识别这张支付宝、微信支付、云闪付或普通收据图片。
只输出一个 JSON 对象，不要 Markdown：
{"text":"图片中的完整文字，保留换行","amount":数字或null,"merchant":"真实收款商家或付款对象，不要填支付平台","date":"YYYY-MM-DD或null","type":"expense或income","categoryId":"分类id"}
金额必须是本次实际支付或收入总额，不要选择优惠、找零、余额或订单号。退款和收入才使用 income。
可用分类（id:名称）：$categories。无法判断时支出用 cat_other，收入用 cat_other_income。
''';
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient
          .post(
            Uri.parse(store.settings.aiEndpoint),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${store.settings.aiApiKey}',
            },
            body: jsonEncode({
              'model': cloudVisionModel,
              'temperature': 0.1,
              'messages': [
                {
                  'role': 'user',
                  'content': [
                    {
                      'type': 'image_url',
                      'image_url': {
                        'url':
                            'data:${image.mimeType};base64,${base64Encode(image.bytes)}',
                      },
                    },
                    {'type': 'text', 'text': prompt},
                  ],
                },
              ],
            }),
          )
          .timeout(const Duration(seconds: 45));
      if (response.statusCode != 200) {
        throw OcrException('GLM HTTP ${response.statusCode}');
      }
      final decoded =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final choices = decoded['choices'] as List?;
      if (choices == null || choices.isEmpty) {
        throw const OcrException('Empty GLM response');
      }
      final message = choices.first['message'] as Map<String, dynamic>?;
      final content = _messageText(message?['content']);
      final start = content.indexOf('{');
      final end = content.lastIndexOf('}');
      if (start < 0 || end <= start) {
        throw const OcrException('No JSON in GLM response');
      }
      final object =
          jsonDecode(content.substring(start, end + 1)) as Map<String, dynamic>;
      return _fromCloudJson(object, store, l10n);
    } finally {
      if (client == null) httpClient.close();
    }
  }

  static String _messageText(dynamic content) {
    if (content is String) return content;
    if (content is List) {
      return content
          .whereType<Map>()
          .map((part) => part['text']?.toString() ?? '')
          .join('\n');
    }
    return '';
  }

  static OcrDraft _fromCloudJson(
    Map<String, dynamic> object,
    AppStore store,
    L10n l10n,
  ) {
    final rawText = (object['text'] ?? object['rawText'] ?? '')
        .toString()
        .trim();
    final merchant = (object['merchant'] ?? '').toString().trim();
    final parsed = ReceiptParser.parse(
      '$merchant\n$rawText',
      store,
      l10n,
      usedCloud: true,
    );
    final type = object['type']?.toString() == 'income'
        ? TxnType.income
        : object['type']?.toString() == 'expense'
        ? TxnType.expense
        : parsed.type;
    var categoryId = object['categoryId']?.toString();
    if (store.categoryById(categoryId) == null) categoryId = parsed.categoryId;
    final amount = object['amount'] is num
        ? (object['amount'] as num).toDouble().abs()
        : double.tryParse(object['amount']?.toString() ?? '')?.abs();
    return OcrDraft(
      amount: amount != null && amount > 0 ? amount : parsed.amount,
      merchant: merchant.isNotEmpty ? merchant : parsed.merchant,
      date: parseDateLoose(object['date']?.toString() ?? '') ?? parsed.date,
      type: type,
      categoryId:
          categoryId ??
          (type == TxnType.income ? 'cat_other_income' : 'cat_other'),
      rawText: rawText,
      usedCloud: true,
    );
  }
}
