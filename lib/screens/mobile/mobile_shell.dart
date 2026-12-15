// lib/screens/mobile/mobile_shell.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/gadget.dart';
import '../../providers/auth_provider.dart';
import '../../providers/gadget_provider.dart';
import '../../utils/app_theme.dart';
import '../../utils/layout.dart';
import '../../widgets/mobile/mobile_bottom_nav.dart';
import '../../widgets/mobile/register_sheet.dart';
import '../add_edit_screen.dart';
import '../home_screen.dart';

/// 画面幅600px未満のときに表示するスマホ専用シェル。
/// 下部ナビゲーション＋4つのタブ（所有中／購入予定／売却予定／設定）＋登録シートを束ねる。
/// ガジェットの詳細・登録などの画面に移動しても下部ナビが常に表示され続けるよう、
/// タブの中身用に専用のNavigatorを1つ持たせ、そこにpushする。
class MobileShell extends StatefulWidget {
  const MobileShell({super.key});

  @override
  State<MobileShell> createState() => _MobileShellState();
}

class _MobileShellState extends State<MobileShell> {
  final _innerNavigatorKey = GlobalKey<NavigatorState>();
  final _tabNotifier = ValueNotifier<HomeTab>(HomeTab.owned);

  @override
  void dispose() {
    _tabNotifier.dispose();
    super.dispose();
  }

  void _goTo(HomeTab tab) {
    _innerNavigatorKey.currentState?.popUntil((route) => route.isFirst);
    _tabNotifier.value = tab;
  }

  void _push(Widget screen) {
    _innerNavigatorKey.currentState?.push(MaterialPageRoute(builder: (_) => screen));
  }

  void _onRegisterTap() {
    showRegisterSheet(
      context,
      onRegisterGadget: () => _push(const AddEditScreen()),
      onRecordSale: () => showSellPickerDialog(
        context,
        context.read<GadgetProvider>(),
        onPick: (Gadget g) => _push(AddEditScreen(gadget: g, openSaleMode: true)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        top: false,
        bottom: false,
        child: Navigator(
          key: _innerNavigatorKey,
          onGenerateRoute: (settings) => MaterialPageRoute(
            builder: (_) => ValueListenableBuilder<HomeTab>(
              valueListenable: _tabNotifier,
              builder: (context, tab, _) => IndexedStack(
                index: tab.index,
                children: HomeTab.values.map((t) => _MobileTabPage(tab: t)).toList(),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: ValueListenableBuilder<HomeTab>(
        valueListenable: _tabNotifier,
        builder: (context, tab, _) => MobileBottomNav(
          current: tab,
          onSelect: _goTo,
          onRegister: _onRegisterTap,
        ),
      ),
    );
  }
}

/// 各タブのページ：上部ヘッダー（タイトル・アカウント）＋タブの中身。
class _MobileTabPage extends StatelessWidget {
  final HomeTab tab;
  const _MobileTabPage({required this.tab});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return Container(
      color: AppColors.surface,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: EdgeInsets.only(
              top: MediaQuery.of(context).padding.top,
              left: kHorizontalPadding, right: 8,
            ),
            child: SizedBox(
              height: 56,
              child: Row(
                children: [
                  Expanded(
                    child: Text('${tab.emoji} ${tab.label}',
                        style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary)),
                  ),
                  IconButton(
                    icon: CircleAvatar(
                      radius: 14,
                      backgroundImage: auth.user?.photoURL != null
                          ? NetworkImage(auth.user!.photoURL!)
                          : null,
                      child: auth.user?.photoURL == null
                          ? const Icon(Icons.person, size: 16)
                          : null,
                    ),
                    onPressed: () => showUserSheet(context),
                  ),
                ],
              ),
            ),
          ),
          Expanded(child: tab.body),
        ],
      ),
    );
  }
}
