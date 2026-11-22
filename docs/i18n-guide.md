# 语言贡献指南

掌中账目前内置 4 门语言：简体中文（zh，基准语言）、繁體中文（zhHant）、English（en）、한국어（ko）。所有文案由社区共同维护，欢迎直接提 Pull Request 新增或改进语言。

## 文案的组织方式

- 文案按语言拆分在 `lib/core/l10n/` 目录：
  - `strings_zh.dart` —— **基准文件**，key 清单与分区以此为准
  - `strings_zh_hant.dart` / `strings_en.dart` / `strings_ko.dart`
- 每个文件是一个扁平 map：`'key': '译文'`
- 取词入口是 `lib/core/l10n.dart` 的 `L10n.t(key)`，缺译自动回退简体中文
- `{xxx}` 形式的占位符由代码传入参数（如 `{amount}`、`{n}`），**必须原样保留**

## 新增一门语言的完整步骤

1. **复制基准文件**：把 `strings_zh.dart` 复制为 `strings_<code>.dart`（如法语 `strings_fr.dart`），把常量名改为 `kStringsFr`
2. **翻译**：逐条翻译 value，保持：
   - key 一字不改
   - `{xxx}` 占位符原样保留、数量一致
   - 分区注释可以保留中文，便于对照
3. **注册语言**（共 4 处，都有现成注释可对照）：
   - `lib/core/l10n.dart`：`t()` 的查表 switch 加 `'fr' => kStringsFr`
   - `lib/app.dart`：`locale` switch 加 `'fr' => const Locale('fr', 'FR')`，`supportedLocales` 加 `Locale('fr', 'FR')`
   - `lib/screens/settings_screen.dart`：语言下拉加一项 `DropdownMenuItem(value: 'fr', child: Text('Français'))`
4. **本地校验**：
   - `flutter test test/l10n_test.dart` —— 会校验键集合一致、占位符一致、无空值，全绿才算过
   - `flutter run` 后在设置里切到新语言，把主要页面过一遍
5. **提交 Pull Request**：标题写清语言，如 `i18n: add French (fr)`

## 改进现有语言

直接修改对应 `strings_*.dart` 中的 value（不改 key），跑 `flutter test test/l10n_test.dart` 后提 PR。韩国语当前由机器辅助翻译，欢迎母语贡献者直接润色。

## 已知限制（翻译帮不上忙的部分）

- **AI 本地意图解析**（`lib/core/ai_service.dart` 的关键词/正则表）目前面向中文与英文表达；其他语言的输入会回退到云端 GLM 解析（需用户自行启用）。欢迎在 PR 中补充关键词表。
- **OCR 票据解析**（`lib/core/ocr_service.dart` 的 `ReceiptParser`）的正则针对中文账单格式；端侧 ML Kit 引擎使用中文脚本模型。
- **数字紧凑单位**：zh 用 万/亿，ko 用 만/억，en 用 K/M，新语言若需本地单位可在 `L10n._compactNumber` 加分支。

## 翻译注意事项

- 语气：应用整体使用轻量口语（韩语用 해요体，英语不用生硬术语），保持同一门语言内风格一致
- 金额示例（如 "50 元"）翻译成本地习惯写法（如 "50,000원"、"$50"）即可，解析器只认数字
- 平台专名（Alipay / WeChat Pay / UnionPay / GLM / Supabase 等）可保留原文或用当地通行译名
- 不确定的条目宁可保守直译，也不要引入新占位符或删掉参数
