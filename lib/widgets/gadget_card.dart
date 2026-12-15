// lib/widgets/gadget_card.dart

import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:provider/provider.dart';
import '../models/gadget.dart';
import '../providers/category_provider.dart';
import '../utils/app_theme.dart';
import '../utils/formatters.dart';
import 'gadget_image.dart';

// ─── 表示モード ──────────────────────────────────────────────────────────────

enum ViewMode { list, grid, compact }

extension ViewModeExt on ViewMode {
  IconData get icon {
    switch (this) {
      case ViewMode.list:    return Icons.view_agenda_outlined;
      case ViewMode.grid:    return Icons.grid_view_outlined;
      case ViewMode.compact: return Icons.view_list_outlined;
    }
  }

  IconData get activeIcon {
    switch (this) {
      case ViewMode.list:    return Icons.view_agenda;
      case ViewMode.grid:    return Icons.grid_view;
      case ViewMode.compact: return Icons.view_list;
    }
  }
}

// ─── リスト用カード ──────────────────────────────────────────────────────────

class GadgetCard extends StatelessWidget {
  final Gadget gadget;
  final bool amountVisible;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onSell;

  const GadgetCard({
    super.key,
    required this.gadget,
    required this.amountVisible,
    required this.onTap,
    required this.onDelete,
    required this.onSell,
  });

  @override
  Widget build(BuildContext context) {
    return Slidable(
      endActionPane: ActionPane(
        motion: const DrawerMotion(),
        children: [
          if (gadget.status != GadgetStatus.sold)
            SlidableAction(
              onPressed: (_) => onSell(),
              backgroundColor: AppColors.profit,
              foregroundColor: Colors.white,
              icon: Icons.sell_outlined,
              label: '売却',
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                bottomLeft: Radius.circular(16),
              ),
            ),
          SlidableAction(
            onPressed: (_) => onDelete(),
            backgroundColor: AppColors.loss,
            foregroundColor: Colors.white,
            icon: Icons.delete_outline,
            label: '削除',
            borderRadius: gadget.status == GadgetStatus.sold
                ? const BorderRadius.only(
                    topLeft: Radius.circular(16),
                    bottomLeft: Radius.circular(16),
                  )
                : BorderRadius.zero,
          ),
        ],
      ),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                _Thumbnail(gadget: gadget, size: 56),
                const SizedBox(width: 12),
                Expanded(child: _CardInfo(gadget: gadget, amountVisible: amountVisible)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── グリッド用カード ────────────────────────────────────────────────────────

class GadgetGridCard extends StatelessWidget {
  final Gadget gadget;
  final bool amountVisible;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onSell;

  const GadgetGridCard({
    super.key,
    required this.gadget,
    required this.amountVisible,
    required this.onTap,
    required this.onDelete,
    required this.onSell,
  });

  @override
  Widget build(BuildContext context) {
    final profit = gadget.profit;
    return GestureDetector(
      onTap: onTap,
      onLongPress: () => _showActions(context),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                _GridImage(gadget: gadget),
                Positioned(
                  top: 8, right: 8,
                  child: StatusBadge(gadget.status),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    gadget.name,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(textOrBlank(gadget.purchaseShop,
                          unknown: gadget.isUnknown(UnknownField.purchaseShop)),
                      style: const TextStyle(fontSize: 10, color: Colors.grey),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 5),
                  Text(
                    formatYenOrBlank(gadget.purchasePrice,
                        unknown: gadget.isUnknown(UnknownField.purchasePrice),
                        masked: !amountVisible),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.primary),
                  ),
                  if (profit != null && amountVisible) ...[
                    const SizedBox(height: 2),
                    Text(
                      formatProfit(profit),
                      style: TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w700,
                        color: profit >= 0 ? AppColors.profit : AppColors.loss,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showActions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(gadget.name,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            ),
            if (gadget.status != GadgetStatus.sold)
              ListTile(
                leading: const Icon(Icons.sell_outlined, color: AppColors.profit),
                title: const Text('売却を記録'),
                onTap: () { Navigator.pop(context); onSell(); },
              ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: AppColors.loss),
              title: const Text('削除', style: TextStyle(color: AppColors.loss)),
              onTap: () { Navigator.pop(context); onDelete(); },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

// ─── コンパクト用カード ──────────────────────────────────────────────────────

class GadgetCompactCard extends StatelessWidget {
  final Gadget gadget;
  final bool amountVisible;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onSell;

  const GadgetCompactCard({
    super.key,
    required this.gadget,
    required this.amountVisible,
    required this.onTap,
    required this.onDelete,
    required this.onSell,
  });

  @override
  Widget build(BuildContext context) {
    return Slidable(
      endActionPane: ActionPane(
        motion: const DrawerMotion(),
        children: [
          if (gadget.status != GadgetStatus.sold)
            SlidableAction(
              onPressed: (_) => onSell(),
              backgroundColor: AppColors.profit,
              foregroundColor: Colors.white,
              icon: Icons.sell_outlined,
              label: '売却',
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(12),
                bottomLeft: Radius.circular(12),
              ),
            ),
          SlidableAction(
            onPressed: (_) => onDelete(),
            backgroundColor: AppColors.loss,
            foregroundColor: Colors.white,
            icon: Icons.delete_outline,
            label: '削除',
            borderRadius: gadget.status == GadgetStatus.sold
                ? const BorderRadius.only(
                    topLeft: Radius.circular(12),
                    bottomLeft: Radius.circular(12),
                  )
                : BorderRadius.zero,
          ),
        ],
      ),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 5,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Row(
            children: [
              _Thumbnail(gadget: gadget, size: 38, radius: 8),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  gadget.name,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatYenOrBlank(gadget.purchasePrice,
                        unknown: gadget.isUnknown(UnknownField.purchasePrice),
                        masked: !amountVisible),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.primary),
                  ),
                  const SizedBox(height: 3),
                  StatusBadge(gadget.status, customLabel: gadget.customStatus),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── 共通サブウィジェット ────────────────────────────────────────────────────

class _Thumbnail extends StatelessWidget {
  final Gadget gadget;
  // nullの場合は固定ピクセルではなく、親（Expanded等）の幅いっぱいに広がる正方形になる。
  final double? size;
  final double radius;
  const _Thumbnail({required this.gadget, this.size, this.radius = 12});

  @override
  Widget build(BuildContext context) {
    final content = gadget.imageUrls.isNotEmpty
        ? Container(
            width: size, height: size,
            decoration: BoxDecoration(
              color: AppColors.accent.withOpacity(0.08),
              borderRadius: BorderRadius.circular(radius),
            ),
            clipBehavior: Clip.antiAlias,
            child: GadgetImage(
              data: gadget.imageUrls.first,
              width: size, height: size, fit: BoxFit.contain,
              placeholder: (_) => _EmojiBox(gadget: gadget, size: size, radius: radius),
              errorWidget: (_, __) => _EmojiBox(gadget: gadget, size: size, radius: radius),
            ),
          )
        : _EmojiBox(gadget: gadget, size: size, radius: radius);

    if (size != null) return content;
    return AspectRatio(aspectRatio: 1, child: content);
  }
}

class _EmojiBox extends StatelessWidget {
  final Gadget gadget;
  final double? size;
  final double radius;
  const _EmojiBox({required this.gadget, this.size, required this.radius});

  @override
  Widget build(BuildContext context) => Container(
    width: size, height: size,
    decoration: BoxDecoration(
      color: AppColors.accent.withOpacity(0.08),
      borderRadius: BorderRadius.circular(radius),
    ),
    child: Center(child: Text(context.watch<CategoryProvider>().displayFor(gadget).emoji,
        style: TextStyle(fontSize: size != null ? size! * 0.42 : 32))),
  );
}

class _GridImage extends StatelessWidget {
  final Gadget gadget;
  const _GridImage({required this.gadget});

  @override
  Widget build(BuildContext context) {
    if (gadget.imageUrls.isNotEmpty) {
      return Container(
        height: 120, width: double.infinity,
        color: AppColors.accent.withOpacity(0.07),
        child: GadgetImage(
          data: gadget.imageUrls.first,
          height: 120, width: double.infinity, fit: BoxFit.contain,
          placeholder: (_) => _GridPlaceholder(gadget: gadget),
          errorWidget: (_, __) => _GridPlaceholder(gadget: gadget),
        ),
      );
    }
    return _GridPlaceholder(gadget: gadget);
  }
}

class _GridPlaceholder extends StatelessWidget {
  final Gadget gadget;
  const _GridPlaceholder({required this.gadget});

  @override
  Widget build(BuildContext context) => Container(
    height: 120, width: double.infinity,
    color: AppColors.accent.withOpacity(0.07),
    child: Center(child: Text(context.watch<CategoryProvider>().displayFor(gadget).emoji,
        style: const TextStyle(fontSize: 44))),
  );
}

class _CardInfo extends StatelessWidget {
  final Gadget gadget;
  final bool amountVisible;
  const _CardInfo({required this.gadget, required this.amountVisible});

  @override
  Widget build(BuildContext context) {
    final profit = gadget.profit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(gadget.name,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.primary),
            maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 3),
        Text('🛒 ${textOrBlank(gadget.purchaseShop, unknown: gadget.isUnknown(UnknownField.purchaseShop))}'
            ' · ${formatDateOrBlank(gadget.purchaseDate, unknown: gadget.isUnknown(UnknownField.purchaseDate))}',
            style: const TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(height: 6),
        Wrap(spacing: 4, runSpacing: 4, children: [
          _CategoryTag(gadget),
          StatusBadge(gadget.status, customLabel: gadget.customStatus),
          ...gadget.tags.take(2).map((t) => _Tag(t)),
        ]),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(formatYenOrBlank(gadget.purchasePrice,
                    unknown: gadget.isUnknown(UnknownField.purchasePrice),
                    masked: !amountVisible),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.primary)),
            if (profit != null && amountVisible)
              Text(formatProfit(profit),
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
                      color: profit >= 0 ? AppColors.profit : AppColors.loss)),
          ],
        ),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  const _Tag(this.text);
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(color: const Color(0xFFF0F2F5), borderRadius: BorderRadius.circular(10)),
    child: Text(text, style: const TextStyle(fontSize: 10, color: Colors.black54)),
  );
}

class _CategoryTag extends StatelessWidget {
  final Gadget gadget;
  const _CategoryTag(this.gadget);
  @override
  Widget build(BuildContext context) {
    final c = context.watch<CategoryProvider>().displayFor(gadget);
    return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(color: const Color(0xFFF0F2F5), borderRadius: BorderRadius.circular(10)),
    child: Text('${c.emoji} ${c.name}',
        style: const TextStyle(fontSize: 10, color: Colors.black54)),
  );
  }
}

class StatusBadge extends StatelessWidget {
  final GadgetStatus status;
  final String? customLabel;
  const StatusBadge(this.status, {super.key, this.customLabel});

  @override
  Widget build(BuildContext context) {
    Color bg, fg;
    String text;
    switch (status) {
      case GadgetStatus.owned:
        bg = const Color(0xFFdbeafe); fg = const Color(0xFF1d4ed8); text = '所有中';
        break;
      case GadgetStatus.sold:
        bg = const Color(0xFFdcfce7); fg = const Color(0xFF15803d); text = '売却済';
        break;
      case GadgetStatus.planToSell:
        bg = const Color(0xFFfef9c3); fg = AppColors.planBadge; text = '売却予定';
        break;
      case GadgetStatus.wanted:
        bg = const Color(0xFFfce7f3); fg = const Color(0xFF9d174d); text = '欲しい';
        break;
      case GadgetStatus.planToBuy:
        bg = const Color(0xFFede9fe); fg = const Color(0xFF5b21b6); text = '購入予定';
        break;
      case GadgetStatus.cancelled:
        bg = const Color(0xFFf3f4f6); fg = Colors.black45; text = '購入見送り';
        break;
      case GadgetStatus.pastOwned:
        bg = const Color(0xFFe5e7eb); fg = const Color(0xFF4b5563); text = '過去に持ってた';
        break;
      case GadgetStatus.custom:
        bg = const Color(0xFFF0F2F5); fg = Colors.black54; text = customLabel ?? 'カスタム';
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Text(text, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}
