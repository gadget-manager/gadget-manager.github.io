// lib/screens/detail_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/gadget.dart';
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
          // 画像スライダー
          SliverAppBar(
            expandedHeight: 154,
            pinned: true,
            backgroundColor: Colors.white,
            flexibleSpace: FlexibleSpaceBar(
              background: _ImageSlider(
                urls: g.imageUrls,
                emoji: category.emoji,
                currentIndex: _imgIndex,
                onChanged: (i) => setState(() => _imgIndex = i),
              ),
            ),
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
                  // 今持ってるもの ⇄ 過去に持ってたもの
                  _PastMoveButton(gadget: g),
                  const SizedBox(height: 14),

                  // ─── Amazonで見る ────────────────────────────────
                  if (g.productUrl != null) ...[
                    _ProductLinkButton(url: g.productUrl!),
                    const SizedBox(height: 14),
                  ],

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
      // 所有中・売却予定・カスタムの場合は、その上に「売却を記録」を表示。
      bottomNavigationBar: SafeArea(
        child: ContentWidth(
          child: Padding(
            padding: const EdgeInsets.all(kHorizontalPadding),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (g.status == GadgetStatus.owned ||
                    g.status == GadgetStatus.planToSell ||
                    g.status == GadgetStatus.custom) ...[
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: () =>
                          openGadgetForm(context, gadget: g, openSaleMode: true),
                      icon: const Icon(Icons.sell_outlined),
                      label: const Text('売却を記録'),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        // 左上の←と同じく、この画面を閉じて一覧に戻る
                        child: FilledButton.icon(
                          onPressed: () => Navigator.maybePop(context),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            // 編集ボタン（OutlinedButton）と同じ角丸
                            shape: const StadiumBorder(),
                          ),
                          icon: const Icon(Icons.close),
                          label: const Text('閉じる'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 50,
                        child: OutlinedButton.icon(
                          onPressed: () => openGadgetForm(context, gadget: g),
                          style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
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

class _ImageSlider extends StatelessWidget {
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
  Widget build(BuildContext context) {
    // 画像は横幅いっぱい・比率を保って切り抜き（cover）。画像がないときだけグレーのプレースホルダー。
    final Widget content = urls.isEmpty
        ? _placeholder(Text(emoji, style: const TextStyle(fontSize: 56)))
        : Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                itemCount: urls.length,
                onPageChanged: onChanged,
                itemBuilder: (_, i) => GadgetImage(
                  data: urls[i],
                  fit: BoxFit.cover,
                  width: double.infinity,
                  height: double.infinity,
                  placeholder: (_) => _placeholder(const SizedBox.shrink()),
                  errorWidget: (_, __) =>
                      _placeholder(Icon(Icons.broken_image_outlined, size: 40, color: Colors.grey.shade500)),
                ),
              ),
              if (urls.length > 1)
                Positioned(
                  bottom: 12,
                  left: 0,
                  right: 0,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      urls.length,
                      (i) => AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: i == currentIndex ? 16 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: i == currentIndex ? AppColors.accent : Colors.white70,
                          borderRadius: BorderRadius.circular(3),
                          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 2)],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );

    // 画像を2行分ほど下に配置し、上部のツールバー領域と視覚的に分離する。
    return Column(
      children: [
        const SizedBox(height: 44),
        Expanded(child: content),
      ],
    );
  }

  Widget _placeholder(Widget child) => Container(
        width: double.infinity,
        color: Colors.grey.shade200,
        alignment: Alignment.center,
        child: child,
      );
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
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 8,
      mainAxisSpacing: 8,
      childAspectRatio: 2.4,
      children: children,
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
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
        const SizedBox(height: 2),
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
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: () async {
          final uri = Uri.tryParse(url);
          if (uri != null && await canLaunchUrl(uri)) {
            launchUrl(uri, mode: LaunchMode.externalApplication);
          }
        },
        icon: const Icon(Icons.open_in_new, size: 18),
        label: Text(isAmazon ? 'Amazonで見る' : '商品ページを見る'),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.accent,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 12),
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

    return Row(
      children: _options.map((opt) {
        final (status, label, emoji) = opt;
        final selected = gadget.status == status;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: GestureDetector(
              onTap: uid == null
                  ? null
                  : () => gp.updateGadget(
                      uid, gadget.copyWith(status: status, customStatus: null), []),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: selected ? AppColors.primary : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: selected ? AppColors.primary : Colors.grey.shade200),
                ),
                child: Center(
                  child: Text('$emoji $label',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: selected ? Colors.white : Colors.black54,
                      )),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

/// 今持ってるもの（売る予定も含む）→「過去に持ってたものに移動」、
/// 過去に持ってた →「今持ってるものに戻す」
class _PastMoveButton extends StatelessWidget {
  final Gadget gadget;
  const _PastMoveButton({required this.gadget});

  @override
  Widget build(BuildContext context) {
    final s = gadget.status;
    final GadgetStatus to;
    final String label;
    final IconData icon;
    if (s == GadgetStatus.owned || s == GadgetStatus.custom || s == GadgetStatus.planToSell) {
      to = GadgetStatus.pastOwned; label = '過去に持ってたものに移動'; icon = Icons.archive_outlined;
    } else if (s == GadgetStatus.pastOwned) {
      to = GadgetStatus.owned; label = '今持ってるものに戻す'; icon = Icons.unarchive_outlined;
    } else {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: () async {
            final uid = context.read<AuthProvider>().uid;
            if (uid == null) return;
            final messenger = ScaffoldMessenger.of(context);
            await context.read<GadgetProvider>().updateGadget(
                uid, gadget.copyWith(status: to, customStatus: null), []);
            messenger.showSnackBar(SnackBar(content: Text(
                to == GadgetStatus.pastOwned ? '過去に持ってたものに移動しました' : '今持ってるものに戻しました')));
          },
          style: OutlinedButton.styleFrom(
            shape: const StadiumBorder(),
            foregroundColor: const Color(0xFF4b5563),
            side: BorderSide(color: Colors.grey.shade300),
          ),
          icon: Icon(icon, size: 18),
          label: Text(label),
        ),
      ),
    );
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
