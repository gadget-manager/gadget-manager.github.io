// lib/widgets/mobile/mobile_bottom_nav.dart

import 'package:flutter/material.dart';
import '../../screens/home_screen.dart' show HomeTab, HomeTabExt;
import '../../utils/app_theme.dart';

/// スマホ用の下部ナビ。今持ってるもの／欲しいもの／（登録）／売る予定のもの／過去に持ってたもの／設定。
class MobileBottomNav extends StatelessWidget {
  final HomeTab current;
  final ValueChanged<HomeTab> onSelect;
  final VoidCallback onRegister;

  const MobileBottomNav({
    super.key,
    required this.current,
    required this.onSelect,
    required this.onRegister,
  });

  static const _icons = {
    HomeTab.owned:    Icons.inventory_2_outlined,
    HomeTab.plan:     Icons.shopping_bag_outlined,
    HomeTab.sale:     Icons.sell_outlined,
    HomeTab.past:     Icons.history_rounded,
    HomeTab.settings: Icons.settings_outlined,
  };

  // 下部ナビは幅が狭いので、タブ名を2行に分けて表示する
  static const _navLabels = {
    HomeTab.owned:    '今持ってる\nもの',
    HomeTab.plan:     '欲しい\nもの',
    HomeTab.sale:     '売る予定\nのもの',
    HomeTab.past:     '過去に\n持ってたもの',
    HomeTab.settings: '設定',
  };

  // 登録ボタンを置く位置（左から何番目の枠か）と枠の数
  static const _registerSlot = 2;
  static const _slotCount = 6;

  Widget _item(HomeTab tab) => _NavItem(
        icon: _icons[tab]!,
        label: _navLabels[tab]!,
        selected: current == tab,
        onTap: () => onSelect(tab),
      );

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SizedBox(
        height: 64,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final slotWidth = constraints.maxWidth / _slotCount;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Row(
                  children: [
                    _item(HomeTab.owned),
                    _item(HomeTab.plan),
                    // 登録ボタンのラベル（実体の丸ボタンは上にPositionedで重ねて浮かせる）
                    const Expanded(child: _RegisterLabelSlot()),
                    _item(HomeTab.sale),
                    _item(HomeTab.past),
                    _item(HomeTab.settings),
                  ],
                ),
                Positioned(
                  top: -12,
                  left: slotWidth * (_registerSlot + 0.5) - 24,
                  child: _RegisterButton(onTap: onRegister),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.accent : Colors.grey;
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 64,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 44,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.accent.withValues(alpha: 0.12)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, size: 22, color: color),
                ),
                const SizedBox(height: 2),
                // ラベル欄は2行分の高さで固定し、1行・2行でアイコン位置を揃える
                Container(
                  height: 24,
                  alignment: Alignment.topCenter,
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10,
                        height: 1.15,
                        color: color,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RegisterLabelSlot extends StatelessWidget {
  const _RegisterLabelSlot();

  @override
  Widget build(BuildContext context) {
    // 上の丸ボタン（Positionedで浮かせている実体）の高さぶんだけ空けて、
    // ラベルの位置を他の項目と同じ行に揃える。
    return const SizedBox(
      height: 64,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(height: 26),
          SizedBox(height: 2),
          SizedBox(
            height: 24,
            child: Text(
              '登録',
              style: TextStyle(
                fontSize: 10,
                height: 1.15,
                color: AppColors.accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RegisterButton extends StatelessWidget {
  final VoidCallback onTap;
  const _RegisterButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.accent,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: const Icon(Icons.add_rounded, color: Colors.white, size: 24),
        ),
      ),
    );
  }
}
