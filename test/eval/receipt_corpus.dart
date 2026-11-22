import 'package:ledger_in_hand/core/models.dart';

/// OCR/AI 评测语料：模拟支付宝 / 微信 / 云闪付 / 通用收据的 OCR 文本。
/// 真实截图的补充评测流程见 docs/performance.md 与 docs/verification-checklist.md。
///
/// expect 字段为 null 表示该项不计入该字段的准确率（语料本身无此信息）。
class ReceiptCase {
  final String name;
  final String text;
  final double? expectAmount;
  final String? expectMerchant;
  final DateTime? expectDate;
  final TxnType? expectType;
  final String? expectCategory;

  const ReceiptCase({
    required this.name,
    required this.text,
    this.expectAmount,
    this.expectMerchant,
    this.expectDate,
    this.expectType,
    this.expectCategory,
  });
}

final List<ReceiptCase> kReceiptCorpus = [
  // —— 支付宝 ——
  ReceiptCase(
    name: 'alipay_box_market',
    text: '支付宝\n支付成功\n订单金额 ￥130.00\n优惠金额 ￥1.50\n实付金额 ￥128.50\n'
        '商户全称：杭州盒马网络科技有限公司\n支付时间 2026-11-18 12:30:00',
    expectAmount: 128.50,
    expectMerchant: '杭州盒马网络科技有限公司',
    expectDate: DateTime(2026, 11, 18),
    expectType: TxnType.expense,
    expectCategory: 'cat_other',
  ),
  ReceiptCase(
    name: 'alipay_taobao',
    text: '支付宝\n付款成功\n付款金额 ￥259.00\n收款方全称：淘宝网\n订单号 202611180001\n'
        '付款时间 2026-11-18 09:12',
    expectAmount: 259,
    expectMerchant: '淘宝网',
    expectDate: DateTime(2026, 11, 18),
    expectType: TxnType.expense,
    expectCategory: 'cat_shopping',
  ),
  ReceiptCase(
    name: 'alipay_utilities',
    text: '支付宝\n缴费成功\n金额 ￥86.40\n缴费项目：电费\n户号 3301100011\n缴费时间 2026-11-10 18:00',
    expectAmount: 86.40,
    expectDate: DateTime(2026, 11, 10),
    expectType: TxnType.expense,
    expectCategory: 'cat_utilities',
  ),
  ReceiptCase(
    name: 'alipay_salary',
    text: '支付宝\n收款到账\n收款金额 ￥12,800.00\n付款方：某某科技有限公司\n备注：11月工资\n'
        '到账时间 2026-11-10 10:00',
    expectAmount: 12800,
    expectDate: DateTime(2026, 11, 10),
    expectType: TxnType.income,
    expectCategory: 'cat_salary',
  ),
  ReceiptCase(
    name: 'alipay_topup',
    text: '支付宝\n充值成功\n付款金额 ￥100.00\n收款商户：中国移动\n充值时间 2026-11-05 21:30',
    expectAmount: 100,
    expectMerchant: '中国移动',
    expectDate: DateTime(2026, 11, 5),
    expectType: TxnType.expense,
    expectCategory: 'cat_other',
  ),
  ReceiptCase(
    name: 'alipay_transfer_redpacket',
    text: '支付宝\n转账成功\n转账金额 ￥200.00\n备注：红包\n转账时间 2026-11-01 12:00',
    expectAmount: 200,
    expectDate: DateTime(2026, 11, 1),
    expectType: TxnType.expense,
    expectCategory: 'cat_social',
  ),
  ReceiptCase(
    name: 'alipay_flight_refund',
    text: '支付宝\n退款成功\n退款金额 ￥456.00\n商户：中国东方航空\n退款时间 2026-11-20 15:00',
    expectAmount: 456,
    expectMerchant: '中国东方航空',
    expectDate: DateTime(2026, 11, 20),
    expectType: TxnType.income,
    expectCategory: 'cat_refund',
  ),
  ReceiptCase(
    name: 'alipay_didi',
    text: '支付宝\n支付成功\n付款金额 ￥23.50\n商户名称：滴滴出行\n支付时间 2026/11/17 08:20',
    expectAmount: 23.50,
    expectMerchant: '滴滴出行',
    expectDate: DateTime(2026, 11, 17),
    expectType: TxnType.expense,
    expectCategory: 'cat_taxi',
  ),
  ReceiptCase(
    name: 'alipay_movie',
    text: '支付宝\n支付成功\n实付金额 ￥79.90\n商户全称：万达影城（西湖店）\n支付时间 2026-11-09 19:30',
    expectAmount: 79.90,
    expectMerchant: '万达影城（西湖店）',
    expectDate: DateTime(2026, 11, 9),
    expectType: TxnType.expense,
    expectCategory: 'cat_movies',
  ),
  ReceiptCase(
    name: 'alipay_sams',
    text: '支付宝\n支付成功\n订单金额 ￥1,280.50\n商户全称：山姆会员商店\n支付时间 2026-11-15 15:00',
    expectAmount: 1280.50,
    expectMerchant: '山姆会员商店',
    expectDate: DateTime(2026, 11, 15),
    expectType: TxnType.expense,
    expectCategory: 'cat_supermarket',
  ),
  // —— 微信 ——
  ReceiptCase(
    name: 'wechat_didi',
    text: '微信支付\n付款金额 ¥32.80\n收款方：滴滴出行\n支付时间 2026/11/17 08:20',
    expectAmount: 32.80,
    expectMerchant: '滴滴出行',
    expectDate: DateTime(2026, 11, 17),
    expectType: TxnType.expense,
    expectCategory: 'cat_taxi',
  ),
  ReceiptCase(
    name: 'wechat_market',
    text: '微信支付\n支付金额 ¥158.20\n商户：永辉超市\n交易时间 2026-11-12 18:40',
    expectAmount: 158.20,
    expectMerchant: '永辉超市',
    expectDate: DateTime(2026, 11, 12),
    expectType: TxnType.expense,
    expectCategory: 'cat_supermarket',
  ),
  ReceiptCase(
    name: 'wechat_takeout',
    text: '微信支付\n付款金额 ¥28.50\n收款方：美团外卖\n支付时间 2026-11-13 12:05',
    expectAmount: 28.50,
    expectMerchant: '美团外卖',
    expectDate: DateTime(2026, 11, 13),
    expectType: TxnType.expense,
    expectCategory: 'cat_takeout',
  ),
  ReceiptCase(
    name: 'wechat_redpacket',
    text: '微信支付\n红包\n金额 ¥88.00\n2026-11-01 10:00',
    expectAmount: 88,
    expectDate: DateTime(2026, 11, 1),
    expectType: TxnType.expense,
    expectCategory: 'cat_social',
  ),
  ReceiptCase(
    name: 'wechat_rent',
    text: '微信支付\n转账给房东\n转账金额 ¥3,500.00\n备注：11月房租\n2026-11-01 09:00',
    expectAmount: 3500,
    expectDate: DateTime(2026, 11, 1),
    expectType: TxnType.expense,
    expectCategory: 'cat_rent',
  ),
  ReceiptCase(
    name: 'wechat_refund',
    text: '微信支付\n退款通知\n退款金额 ¥19.90\n商户：京东商城\n2026-11-16 14:22',
    expectAmount: 19.90,
    expectMerchant: '京东商城',
    expectDate: DateTime(2026, 11, 16),
    expectType: TxnType.income,
    expectCategory: 'cat_refund',
  ),
  // —— 云闪付 ——
  ReceiptCase(
    name: 'unionpay_metro',
    text: '云闪付\n交易成功\n交易金额 ￥4.00\n商户：杭州地铁\n交易时间 2026-11-14 08:05',
    expectAmount: 4,
    expectMerchant: '杭州地铁',
    expectDate: DateTime(2026, 11, 14),
    expectType: TxnType.expense,
    expectCategory: 'cat_metro',
  ),
  ReceiptCase(
    name: 'unionpay_fuel',
    text: '云闪付\n交易成功\n交易金额 ￥320.00\n商户全称：中国石化加油站\n交易时间 2026-11-08 17:45',
    expectAmount: 320,
    expectMerchant: '中国石化加油站',
    expectDate: DateTime(2026, 11, 8),
    expectType: TxnType.expense,
    expectCategory: 'cat_fuel',
  ),
  ReceiptCase(
    name: 'unionpay_parking',
    text: '云闪付\n交易成功\n交易金额 ￥10.00\n商户：路面停车收费\n交易时间 2026-11-08 18:10',
    expectAmount: 10,
    expectMerchant: '路面停车收费',
    expectDate: DateTime(2026, 11, 8),
    expectType: TxnType.expense,
    expectCategory: 'cat_parking',
  ),
  ReceiptCase(
    name: 'unionpay_market',
    text: '云闪付\n消费金额 ￥216.75\n商户：大润发超市\n2026-11-03 19:20',
    expectAmount: 216.75,
    expectMerchant: '大润发超市',
    expectDate: DateTime(2026, 11, 3),
    expectType: TxnType.expense,
    expectCategory: 'cat_supermarket',
  ),
  // —— 通用收据 ——
  ReceiptCase(
    name: 'receipt_starbucks',
    text: '商户：星巴克臻选\n实付金额 ￥56.00\n2026-11-15 14:10',
    expectAmount: 56,
    expectMerchant: '星巴克臻选',
    expectDate: DateTime(2026, 11, 15),
    expectType: TxnType.expense,
    expectCategory: 'cat_coffee',
  ),
  ReceiptCase(
    name: 'receipt_hotpot',
    text: '收款方：老码头火锅\n金额：￥268.00\n日期 2026-11-11 19:00',
    expectAmount: 268,
    expectMerchant: '老码头火锅',
    expectDate: DateTime(2026, 11, 11),
    expectType: TxnType.expense,
    expectCategory: 'cat_food',
  ),
  ReceiptCase(
    name: 'receipt_books',
    text: '商户：当当网书店\n订单金额 ￥89.00\n2026-11-06 22:00',
    expectAmount: 89,
    expectMerchant: '当当网书店',
    expectDate: DateTime(2026, 11, 6),
    expectType: TxnType.expense,
    expectCategory: 'cat_books',
  ),
  ReceiptCase(
    name: 'receipt_gym',
    text: '商户：中航健身会\n会员卡续费 ￥1,980.00\n2026-11-02 11:00',
    expectAmount: 1980,
    expectMerchant: '中航健身会',
    expectDate: DateTime(2026, 11, 2),
    expectType: TxnType.expense,
    expectCategory: 'cat_fitness',
  ),
  ReceiptCase(
    name: 'receipt_pharmacy',
    text: '付款给：老百姓大药房\n付款金额 ￥45.50\n2026-11-07 16:30',
    expectAmount: 45.50,
    expectMerchant: '老百姓大药房',
    expectDate: DateTime(2026, 11, 7),
    expectType: TxnType.expense,
    expectCategory: 'cat_medicine',
  ),
  ReceiptCase(
    name: 'receipt_game',
    text: '商户：Steam游戏平台\n支付金额 ￥268.00\n2026-11-19 23:15',
    expectAmount: 268,
    expectMerchant: 'Steam游戏平台',
    expectDate: DateTime(2026, 11, 19),
    expectType: TxnType.expense,
    expectCategory: 'cat_games',
  ),
  ReceiptCase(
    name: 'receipt_salary',
    text: '工资到账\n入账金额 ￥15,000.00\n付款方：公司账户\n2026-11-10 09:30',
    expectAmount: 15000,
    expectDate: DateTime(2026, 11, 10),
    expectType: TxnType.income,
    expectCategory: 'cat_salary',
  ),
  // 已知缺口：仅"奖金发放"无其它收入线索时，本地收入正则判不出 income（记录在案）
  ReceiptCase(
    name: 'receipt_bonus_hard',
    text: '奖金发放\n金额 ￥3,000.00\n2026-11-15 10:00',
    expectAmount: 3000,
    expectDate: DateTime(2026, 11, 15),
    expectType: TxnType.income,
    expectCategory: 'cat_bonus',
  ),
  ReceiptCase(
    name: 'receipt_utilities_grid',
    text: '国网缴费\n电费 ￥128.00\n2026-11-04 08:00',
    expectAmount: 128,
    expectDate: DateTime(2026, 11, 4),
    expectType: TxnType.expense,
    expectCategory: 'cat_utilities',
  ),
  ReceiptCase(
    name: 'receipt_english',
    text: 'Alipay\nPayment successful\nAmount: \$45.20\nMerchant: Starbucks Reserve\n'
        'Time: 2026-11-12 10:00',
    expectAmount: 45.20,
    expectMerchant: 'Starbucks Reserve',
    expectDate: DateTime(2026, 11, 12),
    expectType: TxnType.expense,
    expectCategory: 'cat_coffee',
  ),
];
