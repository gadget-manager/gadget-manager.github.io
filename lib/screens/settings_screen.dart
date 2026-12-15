// lib/screens/settings_screen.dart
//
// 設定画面（栞の設定画面と同じ構成）。
//   👤 アカウント → 📌 ステータス／🗂️ カテゴリ／🏪 購入店／💰 売却先 → 📤 データ → ℹ️ このサービスについて
// PCはタブ内に埋め込み（embedded: true）、スマホは設定タブから表示する。最大幅800pxで中央寄せ。

import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/gadget.dart';
import '../providers/auth_provider.dart';
import '../providers/category_provider.dart';
import '../providers/gadget_provider.dart';
import '../providers/status_provider.dart';
import '../services/gadget_csv.dart';
import '../utils/app_theme.dart';
import '../utils/pwa_install.dart';
import '../utils/responsive_nav.dart';
import '../widgets/manage_bodies.dart';
import 'csv_import_screen.dart';
import 'home_screen.dart' show StatsScreen;
import 'stats_chart_screen.dart';
import '../utils/layout.dart';


// ── アプリ情報・リンク（プライバシーポリシー・利用規約は仮のURL）──
const kAppName = 'ガジェット記録';
const kAppVersion = '1.0.0';  // pubspec.yaml の version と合わせる
const kContactEmail = '0ot5nt.ymgc@gmail.com';
const kPrivacyPolicyUrl = 'https://example.com/gadget-manager/privacy';  // TODO: 本番のURLに差し替え
const kTermsUrl = 'https://example.com/gadget-manager/terms';            // TODO: 本番のURLに差し替え

class SettingsScreen extends StatefulWidget {
  final bool embedded;
  const SettingsScreen({super.key, this.embedded = false});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

enum _ManageKind { status, category, shop, salePlatform }

class _SettingsScreenState extends State<SettingsScreen> {
  final Set<_ManageKind> _expanded = {};

  void _snack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  // ユーザー名をマスク表示（栞と同じ）
  String _maskedName(AuthProvider auth) {
    final user = auth.user;
    if (user == null) return '不明';
    final raw = user.displayName?.isNotEmpty == true
        ? user.displayName!
        : (user.email?.split('@').first ?? '不明');
    if (raw.length <= 3) return '$raw****さん';
    return '${raw.substring(0, 3)}****さん';
  }

  // ── アカウント ──────────────────────────────

  Future<void> _confirmSignOut() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ログアウト'),
        content: const Text('ログアウトしますか？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ログアウト')),
        ],
      ),
    );
    if (ok == true && mounted) await context.read<AuthProvider>().signOut();
  }

  Future<void> _confirmDeleteAccount() async {
    // 1回目の確認
    final first = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('アカウントを削除'),
        content: const Text(
            'アカウントを削除すると、登録したガジェットのデータがすべて完全に削除されます。\n\nこの操作は取り消せません。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('次へ', style: TextStyle(color: Colors.red.shade400)),
          ),
        ],
      ),
    );
    if (first != true || !mounted) return;

    // 2回目の確認
    final second = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('本当に削除しますか？'),
        content: const Text('Googleアカウントの再認証が必要です。\n確認後、アカウントとすべてのデータを削除します。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('削除する',
                style: TextStyle(color: Colors.red.shade600, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (second != true || !mounted) return;

    // 削除が成功するとログイン画面に切り替わりこの画面は消えるため、先に取っておく
    final auth = context.read<AuthProvider>();
    final rootNav = Navigator.of(context, rootNavigator: true);
    final messenger = ScaffoldMessenger.of(context);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(children: [
          CircularProgressIndicator(),
          SizedBox(width: 16),
          Text('削除中...'),
        ]),
      ),
    );
    final success = await auth.deleteAccount();
    rootNav.pop();  // 「削除中」を閉じる
    if (!success) {
      messenger.showSnackBar(const SnackBar(
        content: Text('削除に失敗しました。再度お試しください。'),
        backgroundColor: Colors.red,
      ));
    }
  }

  Future<void> _createShortcut() async {
    final added = await triggerPwaInstall();
    if (!mounted) return;
    _snack(added
        ? 'ホーム画面に追加しました'
        : 'ブラウザのメニュー（⋮）→「ホーム画面に追加」（またはアプリをインストール）から追加できます');
  }

  // ── データ ─────────────────────────────────

  Future<void> _exportCsv() async {
    final gp = context.read<GadgetProvider>();
    final cp = context.read<CategoryProvider>();
    final sp = context.read<StatusProvider>();
    try {
      final csv = GadgetCsv.encode(
        gp.unfiltered,
        categoryName: (g) =>
            cp.itemFor(g.category, g.customCategory)?.name ?? g.category.label,
        statusName: (g) =>
            sp.itemFor(g.status, g.customStatus)?.name ?? g.status.defaultLabel,
      );
      final bytes = GadgetCsv.toBomUtf8(csv);
      final fileName = GadgetCsv.fileName(DateTime.now());

      if (kIsWeb) {
        // Web版はブラウザのダウンロードとして保存する
        await FilePicker.saveFile(fileName: fileName, bytes: bytes);
        return;
      }
      // Android版は一時ファイルに書いて共有シートから保存・共有する
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$fileName');
      await file.writeAsBytes(bytes);
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'text/csv')],
        subject: 'ガジェット記録エクスポート',
      );
    } catch (e) {
      if (mounted) _snack('書き出しに失敗しました: $e');
    }
  }

  Future<void> _importCsv() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv'],
      withData: true,
    );
    final bytes = picked?.files.single.bytes;
    if (bytes == null || !mounted) return;  // キャンセル

    final CsvReadResult result;
    try {
      result = GadgetCsv.read(GadgetCsv.decode(bytes));
    } on FormatException catch (e) {
      // utf8.decodeの失敗もFormatException
      _snack(e.message.startsWith('「') || e.message.startsWith('CSV')
          ? '読み込めませんでした：${e.message}'
          : '読み込めませんでした：UTF-8のCSVを選んでください');
      return;
    }
    if (result.rows.isEmpty && result.errors.isEmpty) {
      _snack('読み込めるデータがありませんでした');
      return;
    }
    pushResponsive<void>(context, CsvImportScreen(result: result));
  }

  // ── このサービスについて ─────────────────────

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted) {
      _snack('ページを開けませんでした：$url');
    }
  }

  Future<void> _openContact() async {
    final uri = Uri(
      scheme: 'mailto',
      path: kContactEmail,
      queryParameters: {'subject': '$kAppName お問い合わせ'},
    );
    if (!await launchUrl(uri) && mounted) {
      _snack('メールアプリを開けませんでした。$kContactEmail までご連絡ください');
    }
  }

  // ── UI ────────────────────────────────────

  Widget _manageSection(_ManageKind kind, String emoji, String title, Widget list) {
    final open = _expanded.contains(kind);
    return _Section(
      title: '$emoji $title',
      child: Column(
        children: [
          ListTile(
            leading: Text(emoji, style: const TextStyle(fontSize: 20)),
            title: Text('$titleを管理', style: const TextStyle(fontSize: 14)),
            subtitle: const Text('追加・編集・並び替え',
                style: TextStyle(fontSize: 12, color: Colors.grey)),
            trailing: AnimatedRotation(
              turns: open ? 0.25 : 0,
              duration: const Duration(milliseconds: 200),
              child: const Icon(Icons.chevron_right, color: Colors.grey),
            ),
            onTap: () => setState(() => open ? _expanded.remove(kind) : _expanded.add(kind)),
          ),
          if (open) ...[
            Divider(height: 1, color: Colors.grey.shade200),
            list,
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    final body = ListView(
      padding: const EdgeInsets.all(kHorizontalPadding),
      children: [
        // ===== アカウント =====
        _Section(
          title: '👤 アカウント',
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.account_circle, size: 32, color: Colors.grey),
                        const SizedBox(width: 12),
                        Text(_maskedName(auth),
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w600,
                                color: AppColors.primary)),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _SmallButton(label: 'ログアウト', onTap: _confirmSignOut),
                        const SizedBox(width: 8),
                        _SmallButton(
                            label: 'アカウント削除',
                            color: Colors.red.shade400,
                            onTap: _confirmDeleteAccount),
                      ],
                    ),
                  ],
                ),
              ),
              if (kIsWeb) ...[
                Divider(height: 1, color: Colors.grey.shade200),
                ListTile(
                  leading: const Text('📱', style: TextStyle(fontSize: 20)),
                  title: const Text('ホーム画面にショートカットを追加',
                      style: TextStyle(fontSize: 14)),
                  subtitle: const Text('タップしてアイコンをホーム画面に作成',
                      style: TextStyle(fontSize: 12, color: Colors.grey)),
                  trailing: const Icon(Icons.add_to_home_screen, color: AppColors.accent),
                  onTap: _createShortcut,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // ===== 管理（ステータス・カテゴリ・購入店・売却先）=====
        _manageSection(_ManageKind.status, '📌', 'ステータス', const StatusManageList()),
        const SizedBox(height: 16),
        _manageSection(_ManageKind.category, '🗂️', 'カテゴリ', const CategoryManageList()),
        const SizedBox(height: 16),
        _manageSection(_ManageKind.shop, '🏪', '購入店', const ShopManageList()),
        const SizedBox(height: 16),
        _manageSection(_ManageKind.salePlatform, '💰', '売却先', const SalePlatformManageList()),
        const SizedBox(height: 16),

        // ===== データ =====
        _Section(
          title: '📤 データ',
          child: Column(
            children: [
              ListTile(
                leading: const Text('📤', style: TextStyle(fontSize: 20)),
                title: const Text('CSVで書き出す（Notion用）', style: TextStyle(fontSize: 14)),
                subtitle: const Text('全データをCSVで保存・共有',
                    style: TextStyle(fontSize: 12, color: Colors.grey)),
                trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                onTap: _exportCsv,
              ),
              Divider(height: 1, color: Colors.grey.shade200),
              ListTile(
                leading: const Text('📥', style: TextStyle(fontSize: 20)),
                title: const Text('CSVから読み込む', style: TextStyle(fontSize: 14)),
                subtitle: const Text('このアプリやNotionから書き出したCSVに対応',
                    style: TextStyle(fontSize: 12, color: Colors.grey)),
                trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                onTap: _importCsv,
              ),
              Divider(height: 1, color: Colors.grey.shade200),
              ListTile(
                leading: const Text('📈', style: TextStyle(fontSize: 20)),
                title: const Text('内訳・収支グラフ', style: TextStyle(fontSize: 14)),
                subtitle: const Text('タブごとの件数・金額、累計収益、月別グラフ',
                    style: TextStyle(fontSize: 12, color: Colors.grey)),
                trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                onTap: () => pushResponsive<void>(context, const StatsChartScreen()),
              ),
              Divider(height: 1, color: Colors.grey.shade200),
              ListTile(
                leading: const Text('📊', style: TextStyle(fontSize: 20)),
                title: const Text('収支を見る', style: TextStyle(fontSize: 14)),
                subtitle: const Text('総購入額・売却総額・累計損益',
                    style: TextStyle(fontSize: 12, color: Colors.grey)),
                trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                onTap: () => pushResponsive<void>(context, const StatsScreen()),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // ===== このサービスについて =====
        _Section(
          title: 'ℹ️ このサービスについて',
          child: Column(
            children: [
              ListTile(
                leading: const Text('📱', style: TextStyle(fontSize: 20)),
                title: const Text(kAppName, style: TextStyle(fontSize: 14)),
                subtitle: const Text('バージョン $kAppVersion',
                    style: TextStyle(fontSize: 12, color: Colors.grey)),
                trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                onTap: () => showAboutDialog(
                  context: context,
                  applicationName: kAppName,
                  applicationVersion: kAppVersion,
                  applicationIcon: const Text('📱', style: TextStyle(fontSize: 40)),
                ),
              ),
              Divider(height: 1, color: Colors.grey.shade200),
              ListTile(
                leading: const Text('📮', style: TextStyle(fontSize: 20)),
                title: const Text('お問合せ', style: TextStyle(fontSize: 14)),
                subtitle: const Text('バグ報告・ご不明点など（$kContactEmail）',
                    style: TextStyle(fontSize: 12, color: Colors.grey)),
                trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                onTap: _openContact,
              ),
              Divider(height: 1, color: Colors.grey.shade200),
              ListTile(
                leading: const Text('🔒', style: TextStyle(fontSize: 20)),
                title: const Text('プライバシーポリシー', style: TextStyle(fontSize: 14)),
                trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                onTap: () => _openUrl(kPrivacyPolicyUrl),
              ),
              Divider(height: 1, color: Colors.grey.shade200),
              ListTile(
                leading: const Text('📄', style: TextStyle(fontSize: 20)),
                title: const Text('利用規約', style: TextStyle(fontSize: 14)),
                trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                onTap: () => _openUrl(kTermsUrl),
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),
      ],
    );

    final constrained = ContentWidth(child: body);
    if (widget.embedded) return constrained;
    return Scaffold(
      appBar: AppBar(title: const Text('⚙️ 設定')),
      body: constrained,
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final Widget child;
  const _Section({required this.title, required this.child});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.primary)),
            ),
            Divider(height: 1, color: Colors.grey.shade200),
            child,
          ],
        ),
      );
}

class _SmallButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Color? color;
  const _SmallButton({required this.label, required this.onTap, this.color});

  @override
  Widget build(BuildContext context) => OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: color ?? Colors.grey.shade700,
          side: BorderSide(color: color?.withValues(alpha: 0.6) ?? Colors.grey.shade400),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
        child: Text(label, style: const TextStyle(fontSize: 12)),
      );
}
