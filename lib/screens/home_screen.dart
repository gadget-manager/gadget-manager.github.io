// lib/screens/home_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/gadget.dart';
import '../models/gadget_groups.dart';
import '../providers/auth_provider.dart';
import '../providers/category_provider.dart';
import '../providers/gadget_provider.dart';
import '../utils/app_theme.dart';
import '../utils/breakpoint.dart';
import '../utils/formatters.dart';
import '../utils/layout.dart';
import '../utils/responsive_nav.dart';
import '../widgets/gadget_card.dart';
import '../widgets/summary_card.dart';
import 'add_edit_screen.dart';
import 'detail_screen.dart';
import 'settings_screen.dart';
import 'mobile/mobile_shell.dart';

/// 画面幅600px未満はスマホ専用シェル（下部ナビ）、600px以上はPC用レイアウト。
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// 上部タブ（PC）・下部ナビ（スマホ）で共通のタブ。
/// 並び順：今持ってるもの／欲しいもの／売る予定のもの／過去に持ってたもの／設定
enum HomeTab { owned, plan, sale, past, settings }

extension HomeTabExt on HomeTab {
  /// 一覧タブに対応するグループ（設定はnull）
  GadgetGroup? get group {
    switch (this) {
      case HomeTab.owned:    return GadgetGroup.owned;
      case HomeTab.plan:     return GadgetGroup.wanted;
      case HomeTab.sale:     return GadgetGroup.toSell;
      case HomeTab.past:     return GadgetGroup.past;
      case HomeTab.settings: return null;
    }
  }

  String get label => group?.label ?? '設定';

  String get emoji => group?.emoji ?? '⚙️';

  Widget get body {
    switch (this) {
      case HomeTab.owned:    return const OwnedTabBody();
      case HomeTab.plan:     return const PlanTabBody();
      case HomeTab.sale:     return const SaleTabBody();
      case HomeTab.past:     return const PastTabBody();
      case HomeTab.settings: return const SettingsTabBody();
    }
  }
}

// ── 表示モード（リスト／グリッド／コンパクト）。PC・スマホで共有し端末に保存する ──
final viewModeNotifier = ValueNotifier<ViewMode>(ViewMode.list);

Future<void> loadViewMode() async {
  final prefs = await SharedPreferences.getInstance();
  final index = prefs.getInt('viewMode') ?? 0;
  if (index < ViewMode.values.length) viewModeNotifier.value = ViewMode.values[index];
}

Future<void> _setViewMode(ViewMode mode) async {
  viewModeNotifier.value = mode;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setInt('viewMode', mode.index);
}

class _HomeScreenState extends State<HomeScreen> {
  HomeTab _tab = HomeTab.owned;
  bool _fabMenuOpen = false;

  @override
  void initState() {
    super.initState();
    loadViewMode();
  }

  @override
  Widget build(BuildContext context) {
    if (isMobileLayout(context)) {
      return const MobileShell();
    }
    final gp = context.watch<GadgetProvider>();

    return Scaffold(
      body: Column(
        children: [
          _buildHeaderArea(gp),
          Expanded(
            child: IndexedStack(
              index: _tab.index,
              children: HomeTab.values.map((t) => t.body).toList(),
            ),
          ),
        ],
      ),
      floatingActionButton: _tab == HomeTab.settings ? null : _buildFab(gp),
    );
  }

  /// タイトル行＋タブ。白背景と下境界線は全幅、中身は設定画面と同じ最大幅で中央寄せ。
  Widget _buildHeaderArea(GadgetProvider gp) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
          child: Padding(
            // コンテンツ列（SUMMARY・ボタン列・カード）と左右端を揃える
            padding: const EdgeInsets.symmetric(horizontal: kHorizontalPadding),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [_buildHeader(), _buildNavTabs(gp)],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final auth = context.read<AuthProvider>();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          const Text('📦 ガジェット記録',
              style: TextStyle(
                  fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.primary)),
          const Spacer(),
          OutlinedButton(
            onPressed: auth.signOut,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: BorderSide(color: Colors.grey.shade300),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('ログアウト', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Widget _buildNavTabs(GadgetProvider gp) {
    final counts = {
      HomeTab.owned: ownedGadgets(gp).length,
      HomeTab.plan:  planGadgets(gp).length,
      HomeTab.sale:  saleGadgets(gp).length,
      HomeTab.past:  pastGadgets(gp).length,
    };
    // 4タブを幅いっぱいに均等配置（スクロールなし）
    return SizedBox(
      key: const ValueKey('homeTabs'),
      height: 48,
      child: Row(
        children: HomeTab.values.map((t) {
          final isActive = _tab == t;
          final count = counts[t];
          return Expanded(
            child: InkWell(
              onTap: () => setState(() {
                _tab = t;
                _fabMenuOpen = false;
              }),
              child: Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: isActive ? AppColors.accent : Colors.transparent,
                      width: 2.5,
                    ),
                  ),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${t.emoji} ${t.label}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                            color: isActive ? AppColors.accent : Colors.grey,
                          )),
                      if (count != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                          decoration: BoxDecoration(
                            color: isActive ? AppColors.accent : Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text('$count',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: isActive ? Colors.white : Colors.black54,
                              )),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildFab(GadgetProvider gp) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      if (_fabMenuOpen) ...[
        _FabMenuItem(
          icon: Icons.playlist_add,
          label: '新規登録',
          onTap: () {
            setState(() => _fabMenuOpen = false);
            showAddGadgetDialog(context);
          },
        ),
        const SizedBox(height: 10),
        _FabMenuItem(
          icon: Icons.sell_outlined,
          label: '売却を記録',
          onTap: () {
            setState(() => _fabMenuOpen = false);
            showSellPickerDialog(context, gp);
          },
        ),
        const SizedBox(height: 14),
      ],
      FloatingActionButton(
        onPressed: () => setState(() => _fabMenuOpen = !_fabMenuOpen),
        backgroundColor: AppColors.accent,
        shape: const CircleBorder(),
        child: Icon(
          _fabMenuOpen ? Icons.close : Icons.playlist_add,
          color: Colors.white,
        ),
      ),
    ],
  );
}

// ── タブごとの振り分け ────────────────────────────────────────────────────────

// 今持ってるもの（所有中・カスタム）。カテゴリの絞り込みが効く一覧から取る
List<Gadget> ownedGadgets(GadgetProvider gp) =>
    gp.gadgets.where((g) => groupOf(g) == GadgetGroup.owned).toList();

// 欲しいもの（欲しい・購入予定・購入見送り）
List<Gadget> planGadgets(GadgetProvider gp) => gp.applySort(
    gp.unfiltered.where((g) => groupOf(g) == GadgetGroup.wanted).toList());

// 売る予定のもの（売却予定）
List<Gadget> saleGadgets(GadgetProvider gp) => gp.applySort(
    gp.unfiltered.where((g) => groupOf(g) == GadgetGroup.toSell).toList());

// 過去に持ってたもの（売却済み・過去に持ってた）
List<Gadget> pastGadgets(GadgetProvider gp) => gp.applySort(
    gp.unfiltered.where((g) => groupOf(g) == GadgetGroup.past).toList());

// ── 一覧タブ共通の中身（サマリー・アクションバー・一覧）──────────────────────────


class _GadgetTabBody extends StatelessWidget {
  final GadgetGroup group;
  final List<Gadget> Function(GadgetProvider) select;
  final String emptyMessage;
  const _GadgetTabBody({required this.group, required this.select, required this.emptyMessage});

  @override
  Widget build(BuildContext context) {
    final gp   = context.watch<GadgetProvider>();
    final list = select(gp);
    return ValueListenableBuilder<ViewMode>(
      valueListenable: viewModeNotifier,
      // 共通の最大幅で中央寄せ（それ未満の幅では全幅）
      builder: (context, viewMode, _) => ContentWidth(
          child: Column(
            children: [
              SummaryCard(group: group),
              _ActionBar(gp: gp, currentMode: viewMode, onModeChanged: _setViewMode),
              Expanded(
                child: gp.loading
                    ? const Center(child: CircularProgressIndicator())
                    : list.isEmpty
                        ? _EmptyState(message: emptyMessage)
                        : _GadgetListView(gadgets: list, gp: gp, viewMode: viewMode),
              ),
            ],
          ),
      ),
    );
  }
}

class OwnedTabBody extends StatelessWidget {
  const OwnedTabBody({super.key});
  @override
  Widget build(BuildContext context) => const _GadgetTabBody(
      group: GadgetGroup.owned,
      select: ownedGadgets, emptyMessage: '今持ってるものはまだありません');
}

class PlanTabBody extends StatelessWidget {
  const PlanTabBody({super.key});
  @override
  Widget build(BuildContext context) => const _GadgetTabBody(
      group: GadgetGroup.wanted,
      select: planGadgets, emptyMessage: '欲しいものはまだありません');
}

class SaleTabBody extends StatelessWidget {
  const SaleTabBody({super.key});
  @override
  Widget build(BuildContext context) => const _GadgetTabBody(
      group: GadgetGroup.toSell,
      select: saleGadgets, emptyMessage: '売る予定のものはありません');
}

class PastTabBody extends StatelessWidget {
  const PastTabBody({super.key});
  @override
  Widget build(BuildContext context) => const _GadgetTabBody(
      group: GadgetGroup.past,
      select: pastGadgets, emptyMessage: '過去に持ってたものはまだありません');
}

// ─── 売却する商品を選ぶピッカー（売却タブFAB／アクションバー共通）───────────────

void showSellPickerDialog(BuildContext context, GadgetProvider gp,
    {void Function(Gadget)? onPick}) {
    // 売却可能な商品（売却済・欲しい・購入予定・購入見送り以外）
    final sellableList = gp.unfiltered.where((g) =>
        g.status != GadgetStatus.sold &&
        g.status != GadgetStatus.wanted &&
        g.status != GadgetStatus.planToBuy &&
        g.status != GadgetStatus.cancelled).toList();

    Gadget? selected;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 16, right: 16, top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('💰 売却を記録',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700,
                      color: AppColors.primary)),
              const SizedBox(height: 16),
              DropdownButtonFormField<Gadget>(
                value: selected,
                decoration: InputDecoration(
                  hintText: '商品を選択...',
                  filled: true,
                  fillColor: const Color(0xFFF8F9FA),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
                items: sellableList.map((g) => DropdownMenuItem(
                  value: g,
                  child: Text(
                    '${context.read<CategoryProvider>().displayFor(g).emoji} ${g.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                )).toList(),
                onChanged: (g) => setSheetState(() => selected = g),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: selected == null ? null : () {
                    Navigator.pop(ctx);
                    final g = selected!;
                    if (onPick != null) {
                      onPick(g);
                    } else {
                      openGadgetForm(context, gadget: g, openSaleMode: true);
                    }
                  },
                  icon: const Icon(Icons.sell_outlined),
                  label: const Text('売却フォームを開く'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
}

// ─── アクションバー（新規登録／購入／売却・ソートプルダウン・表示切替）───────────

class _ActionBar extends StatelessWidget {
  final GadgetProvider gp;
  final ViewMode currentMode;
  final ValueChanged<ViewMode> onModeChanged;

  const _ActionBar({
    required this.gp,
    required this.currentMode,
    required this.onModeChanged,
  });

  @override
  Widget build(BuildContext context) {
    // 白い帯は使わず、SUMMARY・カードと同じ左右余白に収める（左寄せ・コンテンツ幅いっぱい）
    return Container(
      key: const ValueKey('actionBar'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(kHorizontalPadding, 2, kHorizontalPadding, 2),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _QuickActionButtonsRow(gp: gp),
            const SizedBox(width: 12),
            _SortDropdown(gp: gp),
            const SizedBox(width: 8),
            _ViewModeToggle(currentMode: currentMode, onModeChanged: onModeChanged),
          ],
        ),
      ),
    );
  }
}

// 新規登録／購入／売却クイックボタン（アクションバーおよび各タブ上部で共通利用）
class _QuickActionButtonsRow extends StatelessWidget {
  final GadgetProvider gp;
  const _QuickActionButtonsRow({required this.gp});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _QuickActionButton(
          icon: Icons.playlist_add,
          label: '新規登録',
          onTap: () => showAddGadgetDialog(context),
        ),
        const SizedBox(width: 6),
        _QuickActionButton(
          icon: Icons.shopping_bag_outlined,
          label: '購入',
          onTap: () => showAddGadgetDialog(context),
        ),
        const SizedBox(width: 6),
        _QuickActionButton(
          icon: Icons.sell_outlined,
          label: '売却',
          onTap: () => showSellPickerDialog(context, gp),
        ),
      ],
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFFF0F2F5),
    borderRadius: BorderRadius.circular(10),
    child: InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: AppColors.accent),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.accent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _SortDropdown extends StatelessWidget {
  final GadgetProvider gp;
  const _SortDropdown({required this.gp});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: BoxDecoration(
      color: const Color(0xFFF0F2F5),
      borderRadius: BorderRadius.circular(10),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<SortType>(
        value: gp.sortType,
        isDense: true,
        icon: const Icon(Icons.arrow_drop_down, size: 18, color: AppColors.accent),
        style: const TextStyle(
          fontSize: 12,
          color: AppColors.accent,
          fontWeight: FontWeight.w600,
        ),
        items: SortType.values
            .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
            .toList(),
        onChanged: (v) {
          if (v != null) gp.setSort(v);
        },
      ),
    ),
  );
}

class _ViewModeToggle extends StatelessWidget {
  final ViewMode currentMode;
  final ValueChanged<ViewMode> onModeChanged;

  const _ViewModeToggle({required this.currentMode, required this.onModeChanged});

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: const Color(0xFFF0F2F5),
      borderRadius: BorderRadius.circular(10),
    ),
    padding: const EdgeInsets.all(3),
    child: Row(
      children: ViewMode.values.map((mode) {
        final isActive = currentMode == mode;
        return GestureDetector(
          onTap: () => onModeChanged(mode),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 30, height: 28,
            decoration: BoxDecoration(
              color: isActive ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(7),
              boxShadow: isActive
                  ? [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 4)]
                  : [],
            ),
            child: Icon(
              isActive ? mode.activeIcon : mode.icon,
              size: 16,
              color: isActive ? AppColors.accent : Colors.grey,
            ),
          ),
        );
      }).toList(),
    ),
  );
}

// ─── リスト本体（モード振り分け・幅に応じた列数） ────────────────────────────

class _GadgetListView extends StatelessWidget {
  final List<Gadget> gadgets;
  final GadgetProvider gp;
  final ViewMode viewMode;

  const _GadgetListView(
      {required this.gadgets, required this.gp, required this.viewMode});

  // カード1枚の最大幅。これを超えないように列数を増やす（カードが横に伸びすぎない）。
  static double _maxCardWidth(ViewMode mode) {
    switch (mode) {
      case ViewMode.list:    return 520;
      case ViewMode.grid:    return 240;
      case ViewMode.compact: return 520;
    }
  }

  @override
  Widget build(BuildContext context) {
    final mobile = isMobileLayout(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        const hPad = kHorizontalPadding, spacing = 10.0;
        final usable = constraints.maxWidth - hPad * 2;
        // スマホは従来どおり1列。PCは最大幅から列数を決める。
        final cols = mobile
            ? 1
            : ((usable + spacing) / (_maxCardWidth(viewMode) + spacing))
                .ceil()
                .clamp(1, 12);
        final rowCount = (gadgets.length / cols).ceil();
        final rowGap = viewMode == ViewMode.compact ? 6.0 : spacing;

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(hPad, 10, hPad, 100),
          itemCount: rowCount,
          separatorBuilder: (_, __) => SizedBox(height: rowGap),
          itemBuilder: (_, row) {
            if (cols == 1) return _card(context, gadgets[row]);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var c = 0; c < cols; c++) ...[
                  if (c > 0) const SizedBox(width: spacing),
                  Expanded(
                    child: row * cols + c < gadgets.length
                        ? _card(context, gadgets[row * cols + c])
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            );
          },
        );
      },
    );
  }

  Widget _card(BuildContext context, Gadget g) {
    switch (viewMode) {
      case ViewMode.list:
        return GadgetCard(
          gadget: g,
          amountVisible: gp.amountVisible,
          onTap: () => _toDetail(context, g),
          onDelete: () => _confirmDelete(context, g),
          onSell: () => _toSell(context, g),
        );
      case ViewMode.grid:
        return GadgetGridCard(
          gadget: g,
          amountVisible: gp.amountVisible,
          onTap: () => _toDetail(context, g),
          onDelete: () => _confirmDelete(context, g),
          onSell: () => _toSell(context, g),
        );
      case ViewMode.compact:
        return GadgetCompactCard(
          gadget: g,
          amountVisible: gp.amountVisible,
          onTap: () => _toDetail(context, g),
          onDelete: () => _confirmDelete(context, g),
          onSell: () => _toSell(context, g),
        );
    }
  }
}

// ── 共通アクション ──

void _toDetail(BuildContext context, Gadget g) {
  pushResponsive<void>(context, DetailScreen(gadget: g));
}

void _toSell(BuildContext context, Gadget g) {
  openGadgetForm(context, gadget: g, openSaleMode: true);
}

void _confirmDelete(BuildContext context, Gadget g) {
  final auth = context.read<AuthProvider>();
  showDialog(
    context: context,
    builder: (_) => AlertDialog(
      title: const Text('削除確認'),
      content: Text('「${g.name}」を削除しますか？'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('キャンセル')),
        TextButton(
          onPressed: () {
            Navigator.pop(context);
            context.read<GadgetProvider>().deleteGadget(auth.uid!, g);
          },
          child: const Text('削除', style: TextStyle(color: Colors.red)),
        ),
      ],
    ),
  );
}

// ─── 空状態 ──────────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final String message;
  const _EmptyState({this.message = 'ガジェットがまだありません'});
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('📦', style: TextStyle(fontSize: 56)),
        const SizedBox(height: 16),
        Text(message,
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 15, fontWeight: FontWeight.w600, color: Colors.black45)),
        const SizedBox(height: 8),
        const Text('「新規登録」から追加しましょう',
            style: TextStyle(color: Colors.black38)),
      ],
    ),
  );
}

// ─── ガジェット追加（PCはダイアログ、スマホは画面遷移）─────────────────────────

void showAddGadgetDialog(BuildContext context) => openGadgetForm(context);

// ─── 右下FABのスピードダイアル項目（丸いミニボタン＋ラベル）───────────────────

class _FabMenuItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _FabMenuItem({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 6)],
        ),
        child: Text(label,
            style: const TextStyle(
                fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.primary)),
      ),
      const SizedBox(width: 10),
      FloatingActionButton.small(
        heroTag: label,
        onPressed: onTap,
        backgroundColor: Colors.white,
        shape: const CircleBorder(),
        child: Icon(icon, color: AppColors.accent),
      ),
    ],
  );
}

// ─── ユーザーシート ──────────────────────────────────────────────────────────

void showUserSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _UserSheet(auth: context.read<AuthProvider>()),
  );
}

class _UserSheet extends StatelessWidget {
  final AuthProvider auth;
  const _UserSheet({required this.auth});
  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 32,
              backgroundImage: auth.user?.photoURL != null
                  ? NetworkImage(auth.user!.photoURL!)
                  : null,
              child: auth.user?.photoURL == null
                  ? const Icon(Icons.person, size: 32)
                  : null,
            ),
            const SizedBox(height: 12),
            Text(auth.user?.displayName ?? '',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            Text(auth.user?.email ?? '',
                style: const TextStyle(color: Colors.grey, fontSize: 13)),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () { Navigator.pop(context); auth.signOut(); },
                child: const Text('ログアウト'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── 収支画面（設定から開く）──────────────────────────────────────────────────

class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('📊 収支')),
    body: const ContentWidth(child: _StatsTab()),
  );
}

class _StatsTab extends StatelessWidget {
  const _StatsTab();

  @override
  Widget build(BuildContext context) {
    final gp = context.watch<GadgetProvider>();
    final sold = gp.gadgets.where((g) => g.status == GadgetStatus.sold).toList();
    final totalSaleRevenue =
        sold.fold<int>(0, (s, g) => s + (g.saleInfo?.netProfit ?? 0));
    final totalProfit = gp.totalProfit;

    return ListView(
        padding: const EdgeInsets.all(kHorizontalPadding),
        children: [
          _StatCard(
              label: '総購入額',
              value: gp.amountVisible ? formatYen(gp.totalPurchaseAmount) : '¥●●●●',
              icon: '🛒', color: AppColors.accent),
          const SizedBox(height: 12),
          _StatCard(
              label: '売却総額',
              value: gp.amountVisible ? formatYen(totalSaleRevenue) : '¥●●●●',
              icon: '💰', color: Colors.orange),
          const SizedBox(height: 12),
          _StatCard(
            label: '累計損益',
            value: gp.amountVisible ? formatProfit(totalProfit) : '●●●●',
            icon: totalProfit >= 0 ? '📈' : '📉',
            color: totalProfit >= 0 ? AppColors.profit : AppColors.loss,
          ),
          const SizedBox(height: 24),
          const Text('売却済みガジェット',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 12),
          if (sold.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text('売却済みのガジェットはありません',
                    style: TextStyle(color: Colors.grey)),
              ),
            )
          else
            ...sold.map((g) {
              final p = g.profit ?? 0;
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 6)
                  ],
                ),
                child: Row(
                  children: [
                    Text(context.watch<CategoryProvider>().displayFor(g).emoji,
                        style: const TextStyle(fontSize: 28)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(g.name,
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text(
                                '${formatDateOrBlank(g.saleInfo!.saleDate, unknown: g.isUnknown(UnknownField.saleDate))}'
                                ' · ${textOrBlank(g.saleInfo!.platform, unknown: g.isUnknown(UnknownField.salePlatform))}',
                                style: const TextStyle(fontSize: 12, color: Colors.grey)),
                          ]),
                    ),
                    if (gp.amountVisible)
                      Text(formatProfit(p),
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: p >= 0 ? AppColors.profit : AppColors.loss,
                          )),
                  ],
                ),
              );
            }),
        ],
      );
  }
}

class _StatCard extends StatelessWidget {
  final String label, value, icon;
  final Color color;
  const _StatCard(
      {required this.label,
      required this.value,
      required this.icon,
      required this.color});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8)],
    ),
    child: Row(children: [
      Container(
        width: 44, height: 44,
        decoration: BoxDecoration(
            color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
        child: Center(child: Text(icon, style: const TextStyle(fontSize: 22))),
      ),
      const SizedBox(width: 14),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
        Text(value,
            style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.w800, color: color)),
      ]),
    ]),
  );
}

// ─── 設定タブ（PCはタブ内に埋め込み）──────────────────────────────────────────

class SettingsTabBody extends StatelessWidget {
  const SettingsTabBody({super.key});

  @override
  Widget build(BuildContext context) => const SettingsScreen(embedded: true);
}
