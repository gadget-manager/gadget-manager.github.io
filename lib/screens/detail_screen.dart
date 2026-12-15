// lib/screens/detail_screen.dart

import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/gadget.dart';
import '../models/gadget_groups.dart';
import '../providers/auth_provider.dart';
import '../providers/category_provider.dart';
import '../providers/gadget_provider.dart';
import '../providers/status_provider.dart';
import '../services/url_fetch_service.dart';
import '../utils/app_theme.dart';
import '../utils/formatters.dart';
import '../utils/layout.dart';
import '../widgets/gadget_image.dart';
import '../widgets/star_rating.dart';
import 'add_edit_screen.dart';

class DetailScreen extends StatefulWidget {
  final Gadget gadget;
  const DetailScreen({super.key, required this.gadget});

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  int _imgIndex = 0;
  bool _deleting = false;

  /// 確認ダイアログ → 削除 → 詳細を閉じて一覧へ戻り「削除しました」
  Future<void> _confirmDelete(Gadget g) async {
    if (_deleting) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('このガジェットを削除しますか？'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(g.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 8),
            const Text('この操作は取り消せません', style: TextStyle(color: Colors.black54)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('キャンセル'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('削除', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    final uid = context.read<AuthProvider>().uid;
    if (uid == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _deleting = true);
    try {
      await context.read<GadgetProvider>().deleteGadget(uid, g);
    } catch (e) {
      if (mounted) setState(() => _deleting = false);
      messenger.showSnackBar(SnackBar(content: Text('削除に失敗しました: $e')));
      return;
    }
    navigator.pop();
    messenger.showSnackBar(const SnackBar(content: Text('削除しました')));
  }

  @override
  Widget build(BuildContext context) {
    final gp         = context.watch<GadgetProvider>();
    final sp         = context.watch<StatusProvider>();
    final visible    = gp.amountVisible;
    // 編集・ステータス変更の保存後も最新の内容を表示する（Firestoreの更新を反映）
    final g          = gp.unfiltered.where((x) => x.id == widget.gadget.id).firstOrNull
                         ?? widget.gadget;
    final profit     = g.profit;
    final statusItem = sp.itemFor(g.status, g.customStatus);
    final category   = context.watch<CategoryProvider>().displayFor(g);

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.white,
            actions: [
              IconButton(
                tooltip: '編集',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => openGadgetForm(context, gadget: g),
              ),
              IconButton(
                tooltip: '削除',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _confirmDelete(g),
              ),
            ],
          ),

          // 画像：横幅は画面に合わせ、比率そのまま全体を表示（高さは最大300px）
          SliverToBoxAdapter(
            child: _ImageSlider(
              urls: g.imageUrls,
              emoji: category.emoji,
              currentIndex: _imgIndex,
              onChanged: (i) => setState(() => _imgIndex = i),
            ),
          ),

          SliverToBoxAdapter(
            child: ContentWidth(
            child: Padding(
              padding: const EdgeInsets.all(kHorizontalPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // タイトル行
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(g.name,
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.primary)),
                      ),
                      _StatusBadgeLarge(g.status, customLabel: statusItem?.name),
                    ],
                  ),
                  if (g.rating > 0) ...[
                    const SizedBox(height: 6),
                    StarRating(value: g.rating, size: 22),
                  ],
                  if (g.tags.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6, runSpacing: 6,
                      children: g.tags.map((t) => _Chip(t)).toList(),
                    ),
                  ],
                  const SizedBox(height: 14),

                  // ─── ステータスボタン（持ってる／欲しい／検討中）──────
                  _StatusQuickButtons(gadget: g),
                  const SizedBox(height: 8),

                  // ─── Amazonで見る ────────────────────────────────
                  if (g.productUrl != null) ...[
                    _ProductLinkButton(url: g.productUrl!),
                    const SizedBox(height: 8),
                  ],

                  // ─── 売却を記録｜過去に持ってたに移動（今持ってるに戻す）──
                  _ActionRow(gadget: g),

                  // ─── ガジェット情報 ──────────────────────────────
                  _SectionTitle('ガジェット情報'),
                  _InfoGrid(children: [
                    _InfoBox('商品名', g.name),
                    if (g.manufacturer != null && g.manufacturer!.isNotEmpty)
                      _InfoBox('メーカー', g.manufacturer!),
                    if (g.modelNumber != null && g.modelNumber!.isNotEmpty)
                      _InfoBox('型番', g.modelNumber!),
                    _InfoBox('価格', formatYenOrBlank(g.purchasePrice,
                        unknown: g.isUnknown(UnknownField.purchasePrice), masked: !visible)),
                  ]),

                  // ─── カテゴリ ────────────────────────────────────
                  _SectionTitle('カテゴリ'),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8)],
                    ),
                    child: Row(
                      children: [
                        Text(category.emoji, style: const TextStyle(fontSize: 20)),
                        const SizedBox(width: 8),
                        Text(category.name,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.primary)),
                      ],
                    ),
                  ),

                  // ─── 欲しいと思った理由・購入のきっかけ ────────────
                  if (g.wishReason != null && g.wishReason!.isNotEmpty) ...[
                    _SectionTitle('欲しいと思った理由'),
                    _MemoBox(g.wishReason!, emoji: '💗'),
                  ],
                  if (g.purchaseTrigger != null && g.purchaseTrigger!.isNotEmpty) ...[
                    _SectionTitle('購入のきっかけ'),
                    _MemoBox(g.purchaseTrigger!, emoji: '💡'),
                  ],

                  // ─── 売却情報 ───────────────────────────────────
                  if (g.saleInfo != null) ...[
                    _SectionTitle('売却情報'),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF7ED),
                        border: Border.all(color: const Color(0xFFFED7AA)),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('💰 売却記録',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFFC2410C))),
                          const SizedBox(height: 10),
                          _InfoGrid(children: [
                            _InfoBox('売却日', formatDateOrBlank(g.saleInfo!.saleDate,
                                unknown: g.isUnknown(UnknownField.saleDate)), bg: Colors.white),
                            _InfoBox('売却金額',
                                formatYenOrBlank(g.saleInfo!.salePrice,
                                    unknown: g.isUnknown(UnknownField.salePrice), masked: !visible),
                                bg: Colors.white,
                                valueColor: AppColors.profit),
                            _InfoBox('売却先', textOrBlank(g.saleInfo!.platform,
                                unknown: g.isUnknown(UnknownField.salePlatform)), bg: Colors.white),
                            _InfoBox('送料・手数料',
                                visible ? formatYen(g.saleInfo!.shippingFee) : '¥●●●●',
                                bg: Colors.white),
                          ]),
                          if (g.saleInfo!.saleUrl != null) ...[
                            const SizedBox(height: 8),
                            _UrlCard(url: g.saleInfo!.saleUrl!, label: '${g.saleInfo!.platform}で見る', bgColor: Colors.white),
                          ],
                          if (g.saleInfo!.saleMemo != null && g.saleInfo!.saleMemo!.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('売却メモ', style: TextStyle(fontSize: 10, color: Colors.grey)),
                                  const SizedBox(height: 4),
                                  Text(g.saleInfo!.saleMemo!, style: const TextStyle(fontSize: 13, color: AppColors.primary)),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],

                  // ─── 損益 ───────────────────────────────────────
                  if (g.saleInfo != null && profit != null) ...[
                    _SectionTitle('損益'),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: profit >= 0
                              ? [const Color(0xFFF0FDF4), const Color(0xFFDCFCE7)]
                              : [const Color(0xFFFFF1F2), const Color(0xFFFFE4E6)],
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('利益（売却額 − 送料手数料 − 購入額）',
                                  style: TextStyle(fontSize: 10, color: Colors.grey)),
                              const SizedBox(height: 4),
                              Text(
                                visible ? formatProfit(profit) : '●●●●',
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  color: profit >= 0 ? AppColors.profit : AppColors.loss,
                                ),
                              ),
                            ],
                          ),
                          if (visible)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                const Text('購入 → 売却', style: TextStyle(fontSize: 10, color: Colors.grey)),
                                Text(
                                  '${formatYen(g.purchasePrice!)} → ${formatYen(g.saleInfo!.salePrice!)}',
                                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ],

                  // ─── メモ・備考 ──────────────────────────────────
                  if (g.memo != null && g.memo!.isNotEmpty) ...[
                    _SectionTitle('メモ・備考'),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8)],
                      ),
                      child: Text(g.memo!, style: const TextStyle(fontSize: 14, color: Colors.black87, height: 1.6)),
                    ),
                  ],

                  // ─── 購入情報 ───────────────────────────────────
                  _SectionTitle('購入情報'),
                  _InfoGrid(children: [
                    _InfoBox('購入場所', textOrBlank(g.purchaseShop,
                        unknown: g.isUnknown(UnknownField.purchaseShop))),
                    _InfoBox('購入日', formatDateOrBlank(g.purchaseDate,
                        unknown: g.isUnknown(UnknownField.purchaseDate))),
                  ]),

                  const SizedBox(height: 80),
                ],
              ),
            ),
            ),
          ),
        ],
      ),
      // 下部ボタン：左「閉じる」・右「編集」を半分ずつ。
      bottomNavigationBar: SafeArea(
        child: ContentWidth(
          child: Padding(
            padding: const EdgeInsets.all(kHorizontalPadding),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: kButtonHeight,
                        // 左上の←と同じく、この画面を閉じて一覧に戻る（サブボタン）
                        child: OutlinedButton.icon(
                          onPressed: () => Navigator.maybePop(context),
                          icon: const Icon(Icons.close),
                          label: const Text('閉じる'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: kButtonHeight,
                        child: OutlinedButton.icon(
                          onPressed: () => openGadgetForm(context, gadget: g),
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('編集'),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── サブウィジェット ────────────────────────────────────────────────────────

class _ImageSlider extends StatefulWidget {
  final List<String> urls;
  final String emoji;
  final int currentIndex;
  final ValueChanged<int> onChanged;

  const _ImageSlider({
    required this.urls,
    required this.emoji,
    required this.currentIndex,
    required this.onChanged,
  });

  @override
  State<_ImageSlider> createState() => _ImageSliderState();
}

/// 画像は切り抜かず（contain）元の比率で全体を表示する。
/// 横幅は画面に合わせ、高さは表示中の画像の比率から決める（最大300px）。
class _ImageSliderState extends State<_ImageSlider> {
  static const _maxHeight = 300.0;
  static const _placeholderHeight = 160.0;

  List<ImageProvider> _providers = [];
  final Map<int, double> _aspect = {};  // 画像index → 横/縦
  final List<(ImageStream, ImageStreamListener)> _streams = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_ImageSlider old) {
    super.didUpdateWidget(old);
    if (!_sameList(old.urls, widget.urls)) {
      _dispose();
      _aspect.clear();
      _load();
    }
  }

  static bool _sameList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _load() {
    _providers = [];
    for (final (i, url) in widget.urls.indexed) {
      try {
        final provider = gadgetImageProvider(url);
        _providers.add(provider);
        final stream = provider.resolve(ImageConfiguration.empty);
        final listener = ImageStreamListener(
          (info, _) {
            if (!mounted || info.image.height == 0) return;
            setState(() => _aspect[i] = info.image.width / info.image.height);
          },
          onError: (_, __) {},
        );
        stream.addListener(listener);
        _streams.add((stream, listener));
      } catch (_) {
        _providers.add(MemoryImage(Uint8List(0)));
      }
    }
  }

  void _dispose() {
    for (final (stream, listener) in _streams) {
      stream.removeListener(listener);
    }
    _streams.clear();
  }

  @override
  void dispose() {
    _dispose();
    super.dispose();
  }

  Widget _placeholder(Widget child, {double? height}) => Container(
        width: double.infinity,
        height: height,
        color: Colors.grey.shade200,
        alignment: Alignment.center,
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final urls = widget.urls;
    // 画像がないときだけグレーのプレースホルダー
    if (urls.isEmpty) {
      return _placeholder(Text(widget.emoji, style: const TextStyle(fontSize: 56)),
          height: _placeholderHeight);
    }

    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final index = widget.currentIndex.clamp(0, urls.length - 1);
      final aspect = _aspect[index];
      final height = aspect == null
          ? _placeholderHeight
          : (width / aspect).clamp(80.0, _maxHeight);

      return AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: height,
        width: double.infinity,
        color: AppColors.surface,  // 画面の背景色と同じ
        child: Stack(
          fit: StackFit.expand,
          children: [
            PageView.builder(
              itemCount: urls.length,
              onPageChanged: widget.onChanged,
              itemBuilder: (_, i) => Image(
                image: _providers[i],
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
                width: double.infinity,
                height: double.infinity,
                errorBuilder: (_, __, ___) => _placeholder(
                    Icon(Icons.broken_image_outlined, size: 40, color: Colors.grey.shade500)),
              ),
            ),
            if (urls.length > 1)
              Positioned(
                bottom: 10,
                left: 0,
                right: 0,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    urls.length,
                    (i) => AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == widget.currentIndex ? 16 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == widget.currentIndex ? AppColors.blue : Colors.black26,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    });
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 20, 0, 10),
    child: Text(text.toUpperCase(),
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.grey, letterSpacing: 0.5)),
  );
}

class _InfoGrid extends StatelessWidget {
  final List<Widget> children;
  const _InfoGrid({required this.children});
  @override
  Widget build(BuildContext context) {
    // 2列。高さは中身に合わせる（固定比率のグリッドだと余白が空きすぎるため）
    return Column(
      children: [
        for (var i = 0; i < children.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 6),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: children[i]),
                const SizedBox(width: 6),
                Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox()),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _InfoBox extends StatelessWidget {
  final String label, value;
  final Color bg;
  final Color? valueColor;
  const _InfoBox(this.label, this.value, {this.bg = const Color(0xFFF8F9FA), this.valueColor});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
        const SizedBox(height: 1),
        Text(value,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: valueColor ?? AppColors.primary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis),
      ],
    ),
  );
}

class _UrlCard extends StatelessWidget {
  final String url, label;
  final Color bgColor;
  const _UrlCard({required this.url, required this.label, this.bgColor = const Color(0xFFEEF2FF)});
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () async {
      final uri = Uri.tryParse(url);
      if (uri != null && await canLaunchUrl(uri)) launchUrl(uri, mode: LaunchMode.externalApplication);
    },
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          const Text('🔗', style: TextStyle(fontSize: 14)),
          const SizedBox(width: 8),
          Expanded(
            child: Text('$label（タップで開く）',
                style: const TextStyle(fontSize: 12, color: AppColors.accent),
                overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    ),
  );
}

// Amazonで見る／商品ページを見るボタン（URLで外部遷移）
class _ProductLinkButton extends StatelessWidget {
  final String url;
  const _ProductLinkButton({required this.url});

  @override
  Widget build(BuildContext context) {
    final isAmazon = UrlFetchService.isAmazonUrl(url);
    // 「売却を記録」（ブルー塗り）と並んでも強すぎないよう、白背景＋ブルー文字＋ブルー枠
    return SizedBox(
      width: double.infinity,
      height: kButtonHeight,
      child: OutlinedButton.icon(
        onPressed: () async {
          final uri = Uri.tryParse(url);
          if (uri != null && await canLaunchUrl(uri)) {
            launchUrl(uri, mode: LaunchMode.externalApplication);
          }
        },
        icon: const Icon(Icons.open_in_new, size: 18),
        label: Text(isAmazon ? 'Amazonで見る' : '商品ページを見る'),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.blue,
          side: const BorderSide(color: AppColors.blue),
        ),
      ),
    );
  }
}

// ステータスクイック切替ボタン（持ってる／欲しい／検討中）
class _StatusQuickButtons extends StatelessWidget {
  final Gadget gadget;
  const _StatusQuickButtons({required this.gadget});

  static const _options = [
    (GadgetStatus.owned, '持ってる', '✅'),
    (GadgetStatus.wanted, '欲しい', '💗'),
    (GadgetStatus.planToBuy, '検討中', '🤔'),
  ];

  @override
  Widget build(BuildContext context) {
    final gp = context.read<GadgetProvider>();
    final uid = context.read<AuthProvider>().uid;

    // 薄いグレーの角丸バーの中で、選択中だけ白背景＋薄い影
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.segmentBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: _options.map((opt) {
          final (status, label, emoji) = opt;
          final selected = gadget.status == status;
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: uid == null || selected
                  ? null
                  : () => gp.updateGadget(
                      uid, gadget.copyWith(status: status, customStatus: null), []),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: selected ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: selected
                      ? [BoxShadow(color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 4, offset: const Offset(0, 1))]
                      : null,
                ),
                child: Center(
                  child: Text('$emoji $label',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? AppColors.navy : AppColors.segmentText,
                      )),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// 「売却を記録」と「過去に持ってたに移動／今持ってるに戻す」を横に並べる。
/// 売却済みは記録が終わっているので「今持ってるに戻す」だけ。欲しい物には出さない。
class _ActionRow extends StatelessWidget {
  final Gadget gadget;
  const _ActionRow({required this.gadget});

  @override
  Widget build(BuildContext context) {
    final s = gadget.status;
    final isPast = groupOf(gadget) == GadgetGroup.past;
    if (groupOf(gadget) == GadgetGroup.wanted) return const SizedBox.shrink();

    // 半分の幅でも文字が切れないよう、余白と文字を少し小さくする
    const padding = EdgeInsets.symmetric(horizontal: 8);
    const textStyle = TextStyle(fontSize: 13, fontWeight: FontWeight.w700);
    Widget label(String text) =>
        FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1));

    return SizedBox(
      height: kButtonHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (s != GadgetStatus.sold) ...[
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () => openGadgetForm(context, gadget: gadget, openSaleMode: true),
                style: ElevatedButton.styleFrom(padding: padding, textStyle: textStyle),
                icon: const Icon(Icons.sell_outlined, size: 16),
                label: label('売却を記録'),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _move(context, isPast ? GadgetStatus.owned : GadgetStatus.pastOwned),
              style: OutlinedButton.styleFrom(padding: padding, textStyle: textStyle),
              icon: Icon(isPast ? Icons.unarchive_outlined : Icons.archive_outlined, size: 16),
              label: label(isPast ? '今持ってるに戻す' : '過去に持ってたに移動'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _move(BuildContext context, GadgetStatus to) async {
    final uid = context.read<AuthProvider>().uid;
    if (uid == null) return;
    final messenger = ScaffoldMessenger.of(context);
    await context.read<GadgetProvider>().updateGadget(
        uid, gadget.copyWith(status: to, customStatus: null), []);
    messenger.showSnackBar(SnackBar(content: Text(
        to == GadgetStatus.pastOwned ? '過去に持ってたに移動しました' : '今持ってるに戻しました')));
  }
}

class _Chip extends StatelessWidget {
  final String text;
  const _Chip(this.text);
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: const Color(0xFFF0F2F5), borderRadius: BorderRadius.circular(20)),
    child: Text(text, style: const TextStyle(fontSize: 12, color: Colors.black54)),
  );
}

class _MemoBox extends StatelessWidget {
  final String text;
  final String emoji;
  const _MemoBox(this.text, {required this.emoji});
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8)],
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(emoji, style: const TextStyle(fontSize: 16)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text,
              style: const TextStyle(fontSize: 14, color: Colors.black87, height: 1.6)),
        ),
      ],
    ),
  );
}

class _StatusBadgeLarge extends StatelessWidget {
  final GadgetStatus status;
  final String? customLabel;
  const _StatusBadgeLarge(this.status, {this.customLabel});
  @override
  Widget build(BuildContext context) {
    Color bg, fg;
    String text;
    switch (status) {
      case GadgetStatus.owned:
        bg = const Color(0xFFdbeafe); fg = const Color(0xFF1d4ed8); text = '所有中';
      case GadgetStatus.sold:
        bg = const Color(0xFFdcfce7); fg = AppColors.profit; text = '売却済';
      case GadgetStatus.planToSell:
        bg = const Color(0xFFfef9c3); fg = AppColors.planBadge; text = '売却予定';
      case GadgetStatus.wanted:
        bg = const Color(0xFFfce7f3); fg = const Color(0xFF9d174d); text = '欲しい';
      case GadgetStatus.planToBuy:
        bg = const Color(0xFFede9fe); fg = const Color(0xFF5b21b6); text = '購入予定';
      case GadgetStatus.cancelled:
        bg = const Color(0xFFf3f4f6); fg = Colors.black45; text = '購入見送り';
      case GadgetStatus.pastOwned:
        bg = const Color(0xFFe5e7eb); fg = const Color(0xFF4b5563); text = '過去に持ってた';
      case GadgetStatus.custom:
        bg = const Color(0xFFF0F2F5); fg = Colors.black54; text = customLabel ?? 'カスタム';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}
