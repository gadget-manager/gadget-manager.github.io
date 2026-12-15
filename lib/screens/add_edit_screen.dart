// lib/screens/add_edit_screen.dart

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:super_clipboard/super_clipboard.dart';
import '../models/gadget.dart';
import '../providers/auth_provider.dart';
import '../providers/category_provider.dart';
import '../providers/gadget_provider.dart';
import '../providers/sale_platform_provider.dart';
import '../providers/status_provider.dart';
import '../utils/app_theme.dart';
import '../utils/breakpoint.dart';
import '../utils/clipboard_image.dart';
import '../utils/image_compress.dart';
import '../utils/paste_probe.dart';
import '../utils/responsive_nav.dart';
import '../utils/formatters.dart';
import '../utils/layout.dart';
import '../widgets/gadget_image.dart';
import '../widgets/manage_bodies.dart';
import '../widgets/star_rating.dart';

class AddEditScreen extends StatefulWidget {
  final Gadget? gadget;
  final bool openSaleMode;
  final bool asSheet;

  const AddEditScreen({
    super.key,
    this.gadget,
    this.openSaleMode = false,
    this.asSheet = false,
  });

  @override
  State<AddEditScreen> createState() => _AddEditScreenState();
}

// ガジェットの新規登録・編集・売却記録フォームを開く共通ヘルパー。
// PC（600px以上）は幅600pxのダイアログ、スマホは通常の画面遷移。
// ダイアログでは「閉じる／保存」ボタン付きのシート用レイアウトを使う。
Future<void> openGadgetForm(
  BuildContext context, {
  Gadget? gadget,
  bool openSaleMode = false,
}) =>
    pushResponsive<void>(
      context,
      AddEditScreen(
        gadget: gadget,
        openSaleMode: openSaleMode,
        asSheet: !isMobileLayout(context),
      ),
    );

class _AddEditScreenState extends State<AddEditScreen>
    with TickerProviderStateMixin {

  late TabController _tabCtrl;
  bool get isEdit => widget.gadget != null;

  // ── ガジェット情報 ──────────────────────────
  final _nameCtrl          = TextEditingController();
  final _manufacturerCtrl  = TextEditingController();
  final _modelNumberCtrl   = TextEditingController();
  final _urlCtrl           = TextEditingController();
  final _purchaseShopCtrl  = TextEditingController();
  final _purchasePriceCtrl = TextEditingController();
  List<String> _tagList        = [];
  final _tagInputCtrl          = TextEditingController();
  final _memoCtrl          = TextEditingController();
  final _wishReasonCtrl    = TextEditingController();
  final _purchaseTriggerCtrl = TextEditingController();
  GadgetCategory _category       = GadgetCategory.other;
  String?        _customCategoryId;
  GadgetStatus   _status         = GadgetStatus.owned;
  String?        _customStatusId;
  int            _rating         = 0;  // 評価（0〜5。0は未評価）
  DateTime? _purchaseDate;            // null は未設定
  final Set<String> _unknown = {};     // 「不明」にした項目（UnknownField）
  List<String> _existingImageUrls = [];
  List<Uint8List> _newImageFiles  = [];

  // ── 売却情報 ────────────────────────────────
  final _salePlatformCtrl = TextEditingController();
  final _salePriceCtrl    = TextEditingController();
  final _shippingFeeCtrl  = TextEditingController(text: '0');
  final _saleUrlCtrl      = TextEditingController();
  final _saleMemoCtrl     = TextEditingController();
  DateTime? _saleDate;                  // null は未設定

  // 新規登録画面では売却タブは不要（売却は編集画面からのみ）。
  // 欲しい・購入予定でも売却タブ不要。
  bool get _showSaleTab =>
      isEdit &&
      _status != GadgetStatus.wanted &&
      _status != GadgetStatus.planToBuy;

  int get _tabCount => _showSaleTab ? 2 : 1;

  void _rebuildTabCtrl({int? forceIndex}) {
    final newLen = _tabCount;
    if (_tabCtrl.length != newLen) {
      final newIdx = (forceIndex ?? _tabCtrl.index).clamp(0, newLen - 1);
      _tabCtrl.dispose();
      _tabCtrl = TabController(length: newLen, vsync: this, initialIndex: newIdx);
    }
  }

  @override
  void initState() {
    super.initState();
    // Web: 画面が開いている間、Ctrl+V / Cmd+V の貼り付けを受け取る
    installPasteProbe();
    ClipboardEvents.instance?.registerPasteEventListener(_onPasteEvent);
    final initialStatus = widget.gadget?.status ?? GadgetStatus.owned;
    final isWishStatus = initialStatus == GadgetStatus.wanted ||
        initialStatus == GadgetStatus.planToBuy;
    final initialLength = (!isEdit || isWishStatus) ? 1 : 2;
    _tabCtrl = TabController(
      length: initialLength,
      vsync: this,
      initialIndex: (widget.openSaleMode && !isWishStatus) ? 1 : 0,
    );

    if (isEdit) {
      final g = widget.gadget!;
      _nameCtrl.text           = g.name;
      _manufacturerCtrl.text   = g.manufacturer ?? '';
      _modelNumberCtrl.text    = g.modelNumber ?? '';
      _urlCtrl.text            = g.productUrl ?? '';
      _purchaseShopCtrl.text   = g.purchaseShop;
      _purchasePriceCtrl.text  = g.purchasePrice?.toString() ?? '';
      _unknown.addAll(g.unknownFields);
      _tagList                 = List.from(g.tags);
      _memoCtrl.text           = g.memo ?? '';
      _wishReasonCtrl.text     = g.wishReason ?? '';
      _purchaseTriggerCtrl.text = g.purchaseTrigger ?? '';
      _category                = g.category;
      _customCategoryId        = g.customCategory;
      _status                  = g.status;
      _customStatusId          = g.customStatus;
      _rating                  = g.rating;
      _purchaseDate            = g.purchaseDate;
      _existingImageUrls       = List.from(g.imageUrls);

      if (g.saleInfo != null) {
        _salePlatformCtrl.text = g.saleInfo!.platform;
        _salePriceCtrl.text    = g.saleInfo!.salePrice?.toString() ?? '';
        _shippingFeeCtrl.text  = g.saleInfo!.shippingFee.toString();
        _saleUrlCtrl.text      = g.saleInfo!.saleUrl ?? '';
        _saleMemoCtrl.text     = g.saleInfo!.saleMemo ?? '';
        _saleDate              = g.saleInfo!.saleDate;
      }
    }
  }

  @override
  void dispose() {
    ClipboardEvents.instance?.unregisterPasteEventListener(_onPasteEvent);
    _tabCtrl.dispose();
    for (final c in [
      _nameCtrl, _manufacturerCtrl, _modelNumberCtrl,
      _urlCtrl, _purchaseShopCtrl, _purchasePriceCtrl,
      _tagInputCtrl, _memoCtrl, _wishReasonCtrl, _purchaseTriggerCtrl,
      _salePlatformCtrl, _salePriceCtrl, _shippingFeeCtrl,
      _saleUrlCtrl, _saleMemoCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // ── ステータス選択ヘルパー ──────────────────
  bool isStatusSelected(StatusItem item) {
    if (item.isBuiltIn && item.builtInStatus != null) {
      return _status == item.builtInStatus && _customStatusId == null;
    }
    return _status == GadgetStatus.custom && _customStatusId == item.id;
  }

  void selectStatus(StatusItem item) {
    if (item.isBuiltIn && item.builtInStatus != null) {
      _status = item.builtInStatus!;
      _customStatusId = null;
    } else {
      _status = GadgetStatus.custom;
      _customStatusId = item.id;
    }
    _rebuildTabCtrl();
  }

  // ── 「不明」 ───────────────────────────────────
  bool isUnknown(String field) => _unknown.contains(field);

  void setUnknown(String field, bool value) => setState(() {
        if (value) {
          _unknown.add(field);
        } else {
          _unknown.remove(field);
        }
      });

  static int? _parseAmount(TextEditingController c) =>
      int.tryParse(c.text.replaceAll(',', '').trim());

  // ── 画像選択 ─────────────────────────────────
  bool get _imagesFull => _existingImageUrls.length + _newImageFiles.length >= 5;

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickImage({ImageSource source = ImageSource.gallery}) async {
    if (_imagesFull) {
      _showSnack('写真は最大5枚まで追加できます');
      return;
    }
    final picker = ImagePicker();
    // まず端末側で2400pxまで縮めて写真の向きも直し（大きい写真でも重くならない）、
    // そのあと compressImage で1200px・品質85に仕上げる
    final picked = await picker.pickImage(
        source: source, maxWidth: 2400, maxHeight: 2400, imageQuality: 95);
    if (picked == null) return;
    final compressed = await compressImage(await picked.readAsBytes());
    if (!mounted) return;
    if (compressed == null) {
      _showSnack('この画像は読み込めませんでした');
      return;
    }
    setState(() => _newImageFiles.add(compressed));
  }

  // ── クリップボードから貼り付け ─────────────────
  /// 文字入力欄にフォーカスがあるか
  bool get _textFieldFocused =>
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorStateOfType<EditableTextState>() !=
      null;

  /// Web の paste イベント（Ctrl+V / Cmd+V）
  void _onPasteEvent(ClipboardReadEvent event) {
    if (!mounted) return;
    // 文字入力欄での貼り付けで画像が含まれていなければ、普通の文字の貼り付けに任せる
    if (_textFieldFocused && !lastPasteHasImage) return;
    // getClipboardReader() は同期的にブラウザ既定の貼り付けを止める
    final readerFuture = event.getClipboardReader();
    _pasteFrom(() async => readImageFromReader(await readerFuture));
  }

  /// 「📋 貼り付け」ボタン
  Future<void> _pasteFromButton() async {
    if (SystemClipboard.instance == null) {
      _showSnack('この環境ではクリップボードを読めません');
      return;
    }
    await _pasteFrom(readClipboardImage);
  }

  Future<void> _pasteFrom(Future<Uint8List?> Function() read) async {
    if (_imagesFull) {
      _showSnack('写真は最大5枚まで追加できます');
      return;
    }
    Uint8List? raw;
    try {
      raw = await read();
    } catch (e) {
      debugPrint('clipboard read failed: $e');
      _showSnack('クリップボードを読み取れませんでした');
      return;
    }
    if (raw == null) {
      _showSnack('クリップボードに画像がありません');
      return;
    }
    final compressed = await compressImage(raw);
    if (compressed == null) {
      _showSnack('この画像は読み込めませんでした');
      return;
    }
    if (!mounted) return;
    if (_imagesFull) {
      _showSnack('写真は最大5枚まで追加できます');
      return;
    }
    setState(() => _newImageFiles.add(compressed));
    _showSnack('写真を追加しました');
  }

  // ── 保存 ─────────────────────────────────────
  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('商品名を入力してください')),
      );
      return;
    }

    final uid = context.read<AuthProvider>().uid!;
    final gp  = context.read<GadgetProvider>();

    // 必須は商品名だけ。不明の項目は値を null にし、unknownFields に記録する（0 と区別）
    final unknown = Set<String>.from(_unknown);
    bool u(String f) => unknown.contains(f);

    // 売却情報：売却タブがあり、何か入力されているか売却済み／売却記録モードのときだけ持つ
    final saleEntered = widget.openSaleMode ||
        _status == GadgetStatus.sold ||
        _salePlatformCtrl.text.trim().isNotEmpty ||
        _salePriceCtrl.text.trim().isNotEmpty ||
        _saleDate != null ||
        _saleUrlCtrl.text.trim().isNotEmpty ||
        _saleMemoCtrl.text.trim().isNotEmpty ||
        unknown.any(UnknownField.sale.contains);
    SaleInfo? saleInfo;
    if (_showSaleTab && saleEntered) {
      saleInfo = SaleInfo(
        platform:    u(UnknownField.salePlatform) ? '' : _salePlatformCtrl.text.trim(),
        salePrice:   u(UnknownField.salePrice) ? null : _parseAmount(_salePriceCtrl),
        saleDate:    u(UnknownField.saleDate) ? null : _saleDate,
        shippingFee: _parseAmount(_shippingFeeCtrl) ?? 0,
        saleUrl:     _saleUrlCtrl.text.trim().isNotEmpty ? _saleUrlCtrl.text.trim() : null,
        saleMemo:    _saleMemoCtrl.text.trim().isNotEmpty ? _saleMemoCtrl.text.trim() : null,
      );
    } else {
      unknown.removeAll(UnknownField.sale);
    }

    // 売却記録モード、または売却情報を入れたら売却済みにする。
    // ただし「売却予定」はそのまま（売却情報の金額＝売却予定額として使う）。
    // 前からある売却記録では変えない（「今持ってるに戻す」の後の編集で売却済みに戻らないように）
    final status = widget.openSaleMode ||
            (saleInfo != null &&
                widget.gadget?.saleInfo == null &&
                _status != GadgetStatus.planToSell)
        ? GadgetStatus.sold
        : _status;

    final gadget = Gadget(
      id:              isEdit ? widget.gadget!.id : null,
      name:            _nameCtrl.text.trim(),
      manufacturer:    _manufacturerCtrl.text.trim().isNotEmpty ? _manufacturerCtrl.text.trim() : null,
      modelNumber:     _modelNumberCtrl.text.trim().isNotEmpty ? _modelNumberCtrl.text.trim() : null,
      category:        _category,
      customCategory:  _category == GadgetCategory.custom ? _customCategoryId : null,
      status:          status,
      customStatus:    status == GadgetStatus.custom ? _customStatusId : null,
      purchasePrice:   u(UnknownField.purchasePrice) ? null : _parseAmount(_purchasePriceCtrl),
      purchaseDate:    u(UnknownField.purchaseDate) ? null : _purchaseDate,
      purchaseShop:    u(UnknownField.purchaseShop) ? '' : _purchaseShopCtrl.text.trim(),
      productUrl:      _urlCtrl.text.trim().isNotEmpty ? _urlCtrl.text.trim() : null,
      imageUrls:       _existingImageUrls,
      // 1枚目の写真が変わらないときだけ、今のサムネイルを使い続ける（変わったら作り直す）
      thumbnail:       _existingImageUrls.isNotEmpty &&
              _existingImageUrls.first == widget.gadget?.imageUrls.firstOrNull
          ? widget.gadget?.thumbnail
          : null,
      tags:            List<String>.from(_tagList),
      rating:          _rating,
      memo:            _memoCtrl.text.trim().isNotEmpty ? _memoCtrl.text.trim() : null,
      wishReason:      _wishReasonCtrl.text.trim().isNotEmpty ? _wishReasonCtrl.text.trim() : null,
      purchaseTrigger: _purchaseTriggerCtrl.text.trim().isNotEmpty ? _purchaseTriggerCtrl.text.trim() : null,
      saleInfo:        saleInfo,
      createdAt:       isEdit ? widget.gadget!.createdAt : null,
      unknownFields:   unknown,
    );

    try {
      if (isEdit) {
        await gp.updateGadget(uid, gadget, _newImageFiles);
      } else {
        await gp.addGadget(uid, gadget, _newImageFiles);
      }
      if (mounted) Navigator.pop(context);
    } on ImagesTooLargeException {
      _showSnack('写真の合計サイズが大きすぎて保存できません。枚数を減らしてください');
    } on TimeoutException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(
              '保存がタイムアウトしました。写真の枚数やサイズが大きすぎる可能性があります。'
              '枚数を減らすか、画質を下げて再度お試しください。')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('保存に失敗しました: $e')));
      }
    }
  }

  // ── UI ───────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final gp = context.watch<GadgetProvider>();
    final platforms = context.watch<SalePlatformProvider>().platforms;

    if (widget.asSheet) {
      return _buildSheetContent(gp, platforms);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(isEdit ? 'ガジェットを編集' : 'ガジェットを追加'),
        actions: [
          TextButton(
            onPressed: gp.saving ? null : _save,
            child: const Text('保存', style: TextStyle(color: AppColors.accent, fontWeight: FontWeight.w700)),
          ),
        ],
        bottom: _buildTabBar(),
      ),
      body: _buildBody(gp, platforms),
      bottomNavigationBar: SafeArea(
        child: ContentWidth(
          child: Padding(
            padding: const EdgeInsets.all(kHorizontalPadding),
            child: _buildBottomBar(gp),
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildTabBar() {
    if (_showSaleTab) {
      return TabBar(
        controller: _tabCtrl,
        tabs: const [Tab(text: '📦 基本情報'), Tab(text: '💰 売却情報')],
        labelColor: AppColors.accent,
        unselectedLabelColor: Colors.grey,
        indicatorColor: AppColors.accent,
      );
    }
    return PreferredSize(
      preferredSize: const Size.fromHeight(46),
      child: TabBar(
        controller: _tabCtrl,
        tabs: [
          Tab(text: (_status == GadgetStatus.wanted ||
                      _status == GadgetStatus.planToBuy ||
                      _status == GadgetStatus.cancelled)
              ? '🛍️ 購入予定情報'
              : '📦 基本情報'),
        ],
        labelColor: AppColors.accent,
        unselectedLabelColor: Colors.grey,
        indicatorColor: AppColors.accent,
      ),
    );
  }

  Widget _buildBody(GadgetProvider gp, List<SalePlatform> platforms) {
    return _showSaleTab
        ? TabBarView(
            controller: _tabCtrl,
            children: [
              _BasicInfoTab(state: this),
              _SaleInfoTab(state: this, gp: gp, platforms: platforms),
            ],
          )
        : _BasicInfoTab(state: this);
  }

  Widget _buildSaveButton(GadgetProvider gp) {
    // 主要ボタン：テーマのブルー塗り（角丸12・高さ44）
    return SizedBox(
      width: double.infinity,
      height: kButtonHeight,
      child: ElevatedButton(
        onPressed: gp.saving ? null : _save,
        child: gp.saving
            ? const SizedBox(height: 20, width: 20,
                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
            : const Text('💾 保存する'),
      ),
    );
  }

  Widget _buildBottomBar(GadgetProvider gp) {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: kButtonHeight,
            // サブボタン：テーマの白背景＋グレー枠＋ネイビー文字
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('閉じる'),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: _buildSaveButton(gp)),
      ],
    );
  }

  // ── ボトムシート（しおり）表示用レイアウト ──────
  Widget _buildSheetContent(GadgetProvider gp, List<SalePlatform> platforms) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  isEdit ? 'ガジェットを編集' : 'ガジェットを追加',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
        _buildTabBar(),
        Expanded(child: _buildBody(gp, platforms)),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: _buildBottomBar(gp),
          ),
        ),
      ],
    );
  }
}

// ─── 基本情報タブ ─────────────────────────────────────────────────────────

class _BasicInfoTab extends StatefulWidget {
  final _AddEditScreenState state;
  const _BasicInfoTab({required this.state});
  @override
  State<_BasicInfoTab> createState() => _BasicInfoTabState();
}

class _BasicInfoTabState extends State<_BasicInfoTab> {
  _AddEditScreenState get s => widget.state;

  bool get _isWishStatus =>
      s._status == GadgetStatus.wanted ||
      s._status == GadgetStatus.planToBuy ||
      s._status == GadgetStatus.cancelled;

  bool isCategorySelected(CategoryItem item) {
    if (item.isBuiltIn && item.builtInCategory != null) {
      return s._category == item.builtInCategory && s._customCategoryId == null;
    }
    return s._category == GadgetCategory.custom && s._customCategoryId == item.id;
  }

  void selectCategory(CategoryItem item) {
    if (item.isBuiltIn && item.builtInCategory != null) {
      s._category = item.builtInCategory!;
      s._customCategoryId = null;
    } else {
      s._category = GadgetCategory.custom;
      s._customCategoryId = item.id;
    }
  }

  @override
  Widget build(BuildContext context) {
    final statuses   = context.watch<StatusProvider>().statuses;
    final categories = context.watch<CategoryProvider>().categories;

    // スクロール領域は全幅のまま、中身だけ共通の最大幅に収める
    return SingleChildScrollView(
      child: ContentWidth(
      child: Padding(
      padding: const EdgeInsets.all(kHorizontalPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ─── ガジェット情報セクション ─────────────────────
          _FormSection(
            title: '📦 ガジェット情報',
            children: [
              _Label('📸 写真（最大5枚）'),
              _ImagePicker(
                existingUrls: s._existingImageUrls,
                newFiles: s._newImageFiles,
                onAddGallery: () => s._pickImage(source: ImageSource.gallery),
                onAddCamera: () => s._pickImage(source: ImageSource.camera),
                onPaste: s._pasteFromButton,
                onRemoveExisting: (i) => setState(() => s._existingImageUrls.removeAt(i)),
                onRemoveNew: (i) => setState(() => s._newImageFiles.removeAt(i)),
              ),
              const SizedBox(height: 14),

              _Label('📦 商品名 *'),
              TextField(controller: s._nameCtrl,
                  decoration: const InputDecoration(hintText: 'iPhone 15 Pro Max')),
              const SizedBox(height: 14),

              _Label('🏭 メーカー'),
              TextField(controller: s._manufacturerCtrl,
                  decoration: const InputDecoration(hintText: 'Apple')),
              const SizedBox(height: 14),

              _Label('🔢 型番'),
              TextField(controller: s._modelNumberCtrl,
                  decoration: const InputDecoration(hintText: 'A3108')),
              const SizedBox(height: 14),

              _Label('💴 ${_isWishStatus ? "予定" : ""}価格'),
              _WithUnknown(
                value: s.isUnknown(UnknownField.purchasePrice),
                onChanged: (v) => s.setUnknown(UnknownField.purchasePrice, v),
                child: TextField(controller: s._purchasePriceCtrl,
                    enabled: !s.isUnknown(UnknownField.purchasePrice),
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                        hintText: s.isUnknown(UnknownField.purchasePrice) ? '不明' : '59800')),
              ),
              const SizedBox(height: 14),

              _Label('🔗 商品URL'),
              TextField(
                controller: s._urlCtrl,
                decoration: const InputDecoration(hintText: 'https://www.amazon.co.jp/...'),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // ─── 購入情報セクション ────────────────────────
          _FormSection(
            title: '🛒 購入情報',
            children: [
              _Label(_isWishStatus ? '🛒 購入予定店舗' : '🛒 購入場所'),
              _ShopChips(
                shops: context.watch<PurchaseShopProvider>().platforms,
                selected: s._purchaseShopCtrl.text,
                unknown: s.isUnknown(UnknownField.purchaseShop),
                onSelect: (name) => setState(() {
                  s._purchaseShopCtrl.text = name;
                  s._unknown.remove(UnknownField.purchaseShop);
                }),
                onUnknown: () => setState(() {
                  s._purchaseShopCtrl.clear();
                  s._unknown.add(UnknownField.purchaseShop);
                }),
              ),
              const SizedBox(height: 8),
              TextField(controller: s._purchaseShopCtrl,
                  onChanged: (v) {
                    if (v.isNotEmpty && s.isUnknown(UnknownField.purchaseShop)) {
                      s.setUnknown(UnknownField.purchaseShop, false);
                    }
                  },
                  decoration: InputDecoration(
                      hintText: s.isUnknown(UnknownField.purchaseShop)
                          ? '不明'
                          : (_isWishStatus ? '家電量販店、Amazon...' : 'Amazon'))),
              const SizedBox(height: 14),

              _Label(_isWishStatus ? '📅 購入予定日' : '📅 購入日'),
              _WithUnknown(
                value: s.isUnknown(UnknownField.purchaseDate),
                onChanged: (v) => s.setUnknown(UnknownField.purchaseDate, v),
                child: _DatePicker(
                  date: s._purchaseDate,
                  unknown: s.isUnknown(UnknownField.purchaseDate),
                  onPick: (d) => setState(() => s._purchaseDate = d),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // ─── ステータス・カテゴリセクション ────────────────
          _FormSection(
            title: '📌 ステータス・カテゴリ',
            children: [
              _LabelWithEdit('📌 ステータス', onEdit: _editStatuses),
              Wrap(
                spacing: 6, runSpacing: 6,
                children: statuses.map((item) {
                  final sel = s.isStatusSelected(item);
                  return GestureDetector(
                    onTap: () => setState(() => s.selectStatus(item)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: sel ? AppColors.blue : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: sel ? AppColors.blue : AppColors.border),
                      ),
                      child: Text('${item.emoji} ${item.name}',
                        style: TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w600,
                          color: sel ? Colors.white : Colors.black54,
                        )),
                    ),
                  );
                }).toList(),
              ),

              const SizedBox(height: 10),
              _Label('⭐ 評価'),
              StarRating(
                value: s._rating,
                onChanged: (v) => setState(() => s._rating = v),
              ),

              if (_isWishStatus) ...[
                const SizedBox(height: 10),
                _Label('💗 欲しいと思った理由'),
                TextField(
                  controller: s._wishReasonCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(hintText: 'デザインが好き、仕事に必要...'),
                ),
                const SizedBox(height: 10),
                _Label('💡 購入のきっかけ'),
                TextField(
                  controller: s._purchaseTriggerCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(hintText: 'レビュー動画を見た、友人に勧められた...'),
                ),
              ],
              const SizedBox(height: 14),

              _LabelWithEdit('🏷️ カテゴリ', onEdit: _editCategories),
              Wrap(
                spacing: 6, runSpacing: 6,
                children: categories.map((item) {
                  final sel = isCategorySelected(item);
                  return GestureDetector(
                    onTap: () => setState(() => selectCategory(item)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: sel ? AppColors.blue : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: sel ? AppColors.blue : AppColors.border),
                      ),
                      child: Text('${item.emoji} ${item.name}',
                        style: TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w600,
                          color: sel ? Colors.white : Colors.black54,
                        )),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // ─── メモ・備考セクション ──────────────────────
          _FormSection(
            title: '📝 メモ・備考',
            children: [
              TextField(
                controller: s._memoCtrl,
                maxLines: 3,
                decoration: const InputDecoration(hintText: '自由記入...'),
              ),
            ],
          ),
          const SizedBox(height: 14),

          const SizedBox(height: 80),
        ],
      ),
      ),
      ),
    );
  }

  // 設定画面と同じステータス管理／カテゴリ管理を開く。
  // チップ一覧はProviderを監視しているので変更はすぐ反映される。入力中の内容は
  // 親のStateが保持しているので消えない。閉じた後、選択中の項目が削除されていたら既定に戻す。
  Future<void> _editStatuses() async {
    await showManageDialog(context, '📌 ステータスを管理', const StatusManageList());
    if (!mounted) return;
    final statuses = context.read<StatusProvider>().statuses;
    if (!statuses.any(s.isStatusSelected)) {
      setState(() {
        s._status = GadgetStatus.owned;
        s._customStatusId = null;
        s._rebuildTabCtrl();
      });
    }
  }

  Future<void> _editCategories() async {
    await showManageDialog(context, '🏷️ カテゴリを管理', const CategoryManageList());
    if (!mounted) return;
    final categories = context.read<CategoryProvider>().categories;
    if (!categories.any(isCategorySelected)) {
      setState(() {
        s._category = GadgetCategory.other;
        s._customCategoryId = null;
      });
    }
  }
}

// ─── 売却情報タブ ─────────────────────────────────────────────────────────

class _SaleInfoTab extends StatefulWidget {
  final _AddEditScreenState state;
  final GadgetProvider gp;
  final List<SalePlatform> platforms;
  const _SaleInfoTab({required this.state, required this.gp, required this.platforms});
  @override
  State<_SaleInfoTab> createState() => _SaleInfoTabState();
}

class _SaleInfoTabState extends State<_SaleInfoTab> {
  _AddEditScreenState get s => widget.state;

  int? get _purchasePrice => s.isUnknown(UnknownField.purchasePrice)
      ? null : _AddEditScreenState._parseAmount(s._purchasePriceCtrl);
  int? get _salePrice => s.isUnknown(UnknownField.salePrice)
      ? null : _AddEditScreenState._parseAmount(s._salePriceCtrl);
  int get _shippingFee => _AddEditScreenState._parseAmount(s._shippingFeeCtrl) ?? 0;
  int get _profit => _salePrice! - _shippingFee - _purchasePrice!;

  @override
  Widget build(BuildContext context) {
    // 購入額・売却額の両方がわかるときだけ損益を出す
    final hasData = _salePrice != null && _purchasePrice != null;

    // スクロール領域は全幅のまま、中身だけ共通の最大幅に収める
    return SingleChildScrollView(
      child: ContentWidth(
      child: Padding(
      padding: const EdgeInsets.all(kHorizontalPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 購入情報サマリー
          if (widget.state.widget.gadget != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDF4),
                border: Border.all(color: const Color(0xFFBBF7D0)),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(children: [
                Text(context.watch<CategoryProvider>()
                        .displayOf(s._category, s._customCategoryId).emoji,
                    style: const TextStyle(fontSize: 24)),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s._nameCtrl.text,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  Text(
                    '購入価格：${formatYenOrBlank(_purchasePrice, unknown: s.isUnknown(UnknownField.purchasePrice))}'
                    '　(${formatDateOrBlank(s._purchaseDate, unknown: s.isUnknown(UnknownField.purchaseDate))}'
                    ' · ${textOrBlank(s._purchaseShopCtrl.text, unknown: s.isUnknown(UnknownField.purchaseShop))})',
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ])),
              ]),
            ),
            const SizedBox(height: 14),
          ],

          // 売却先
          _Label('🏪 売却先'),
          Wrap(
            spacing: 8, runSpacing: 8,
            children: [
              ...widget.platforms.map((p) {
              final sel = s._salePlatformCtrl.text == p.name &&
                  !s.isUnknown(UnknownField.salePlatform);
              return GestureDetector(
                onTap: () => setState(() {
                  s._salePlatformCtrl.text = p.name;
                  s._unknown.remove(UnknownField.salePlatform);
                }),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: sel ? AppColors.blue : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: sel ? AppColors.blue : AppColors.border),
                  ),
                  child: Text('${p.emoji} ${p.name}',
                      style: TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w600,
                          color: sel ? Colors.white : Colors.black54)),
                ),
              );
            }),
              _UnknownChip(
                selected: s.isUnknown(UnknownField.salePlatform),
                large: true,
                onTap: () => setState(() {
                  s._salePlatformCtrl.clear();
                  s._unknown.add(UnknownField.salePlatform);
                }),
              ),
            ],
          ),
          GestureDetector(
            onTap: () => showManageDialog(
                context, '💰 売却先を管理', const SalePlatformManageList()),
            child: const Padding(
              padding: EdgeInsets.only(top: 6, bottom: 2),
              child: Text('＋ カスタマイズはこちら',
                  style: TextStyle(fontSize: 11, color: AppColors.accent)),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: s._salePlatformCtrl,
            onChanged: (v) {
              if (v.isNotEmpty && s.isUnknown(UnknownField.salePlatform)) {
                s.setUnknown(UnknownField.salePlatform, false);
              }
            },
            decoration: InputDecoration(
                hintText: s.isUnknown(UnknownField.salePlatform)
                    ? '不明'
                    : 'またはショップ名を直接入力...'),
          ),
          const SizedBox(height: 14),

          // 金額・日付（それぞれ「不明」チェックつき）
          _Label('💴 売却金額'),
          _WithUnknown(
            value: s.isUnknown(UnknownField.salePrice),
            onChanged: (v) => s.setUnknown(UnknownField.salePrice, v),
            child: TextField(
              controller: s._salePriceCtrl,
              enabled: !s.isUnknown(UnknownField.salePrice),
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                  hintText: s.isUnknown(UnknownField.salePrice) ? '不明' : '45000'),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: 14),
          _Label('📅 売却日'),
          _WithUnknown(
            value: s.isUnknown(UnknownField.saleDate),
            onChanged: (v) => s.setUnknown(UnknownField.saleDate, v),
            child: _DatePicker(
                date: s._saleDate,
                unknown: s.isUnknown(UnknownField.saleDate),
                onPick: (d) => setState(() => s._saleDate = d)),
          ),
          const SizedBox(height: 14),

          // 送料・手数料
          _Label('🚚 送料・手数料（任意）'),
          TextField(
            controller: s._shippingFeeCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(hintText: '0'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),

          // 出品URL
          _Label('🔗 出品URL（任意）'),
          TextField(controller: s._saleUrlCtrl,
              decoration: const InputDecoration(hintText: 'https://jp.mercari.com/...')),
          const SizedBox(height: 14),

          // 売却メモ
          _Label('📝 売却メモ（任意）'),
          TextField(
            controller: s._saleMemoCtrl,
            maxLines: 3,
            decoration: const InputDecoration(hintText: '箱・付属品あり。即日発送...'),
          ),
          const SizedBox(height: 16),

          // 損益プレビュー
          if (hasData)
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: _profit >= 0
                      ? [const Color(0xFFF0FDF4), const Color(0xFFDCFCE7)]
                      : [const Color(0xFFFFF1F2), const Color(0xFFFFE4E6)],
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('📊 損益プレビュー',
                      style: TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w700,
                        color: _profit >= 0
                            ? const Color(0xFF166534)
                            : AppColors.loss,
                      )),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${formatYen(_salePrice!)} − ${formatYen(_shippingFee)}手数料 − ${formatYen(_purchasePrice!)} =',
                          style: const TextStyle(fontSize: 12, color: Colors.black54),
                        ),
                      ),
                      Text(
                        formatProfit(_profit),
                        style: TextStyle(
                          fontSize: 20, fontWeight: FontWeight.w800,
                          color: _profit >= 0 ? AppColors.profit : AppColors.loss,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

          const SizedBox(height: 80),
        ],
      ),
      ),
      ),
    );
  }
}

// ─── 汎用ウィジェット ────────────────────────────────────────────────────────

class _FormSection extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _FormSection({required this.title, required this.children});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 8)],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: const TextStyle(
                fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primary)),
        const SizedBox(height: 10),
        ...children,
      ],
    ),
  );
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.black54)),
  );
}

class _ShopChips extends StatelessWidget {
  final List<SalePlatform> shops;
  final String selected;
  final bool unknown;
  final ValueChanged<String> onSelect;
  final VoidCallback onUnknown;
  const _ShopChips({
    required this.shops,
    required this.selected,
    required this.unknown,
    required this.onSelect,
    required this.onUnknown,
  });

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6, runSpacing: 6,
    children: [
      ...shops.map((p) {
      final sel = !unknown && selected == p.name;
      return GestureDetector(
        onTap: () => onSelect(p.name),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: sel ? AppColors.blue : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: sel ? AppColors.blue : AppColors.border),
          ),
          child: Text('${p.emoji} ${p.name}',
              style: TextStyle(
                fontSize: 11, fontWeight: FontWeight.w600,
                color: sel ? Colors.white : Colors.black54,
              )),
        ),
      );
    }),
      _UnknownChip(selected: unknown, onTap: onUnknown),
    ],
  );
}

/// 選択肢の最後に置く「不明」チップ
class _UnknownChip extends StatelessWidget {
  final bool selected;
  final bool large;
  final VoidCallback onTap;
  const _UnknownChip({required this.selected, required this.onTap, this.large = false});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: large
          ? const EdgeInsets.symmetric(horizontal: 14, vertical: 7)
          : const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: selected ? AppColors.blue : Colors.white,
        borderRadius: BorderRadius.circular(large ? 20 : 16),
        border: Border.all(color: selected ? AppColors.blue : AppColors.border),
      ),
      child: Text('❓ 不明',
          style: TextStyle(
            fontSize: large ? 13 : 11, fontWeight: FontWeight.w600,
            color: selected ? Colors.white : Colors.black54,
          )),
    ),
  );
}

/// 入力欄の横に「不明」チェックを付ける
class _WithUnknown extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final Widget child;
  const _WithUnknown({required this.value, required this.onChanged, required this.child});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: child),
      const SizedBox(width: 4),
      InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.only(right: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Checkbox(
                value: value,
                onChanged: (v) => onChanged(v ?? false),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              const Text('不明', style: TextStyle(fontSize: 13, color: Colors.black54)),
            ],
          ),
        ),
      ),
    ],
  );
}

class _LabelWithEdit extends StatelessWidget {
  final String text;
  final VoidCallback onEdit;
  const _LabelWithEdit(this.text, {required this.onEdit});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: _Label(text)),
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: TextButton(
          onPressed: onEdit,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.accent,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          child: const Text('✏️ 編集'),
        ),
      ),
    ],
  );
}

class _DatePicker extends StatelessWidget {
  final DateTime? date;          // null は未設定
  final bool unknown;            // 不明のときは入力できない
  final ValueChanged<DateTime> onPick;
  const _DatePicker({required this.date, required this.onPick, this.unknown = false});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: unknown ? null : () async {
      final picked = await showDatePicker(
        context: context,
        initialDate: date ?? DateTime.now(),
        firstDate: DateTime(2000),
        lastDate: DateTime.now().add(const Duration(days: 365)),
        locale: const Locale('ja', 'JP'),
      );
      if (picked != null) onPick(picked);
    },
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: unknown ? const Color(0xFFF7F7F9) : const Color(0xFFF0F2F5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        const Text('📅', style: TextStyle(fontSize: 16)),
        const SizedBox(width: 8),
        Text(
            unknown ? '不明' : (date == null ? '未設定（タップして選択）' : formatDate(date!)),
            style: TextStyle(
              fontSize: 14,
              fontWeight: date == null || unknown ? FontWeight.w400 : FontWeight.w600,
              color: date == null || unknown ? Colors.grey : null,
            )),
      ]),
    ),
  );
}

class _ImagePicker extends StatelessWidget {
  final List<String> existingUrls;
  final List<Uint8List> newFiles;
  final VoidCallback onAddGallery;
  final VoidCallback onAddCamera;
  final VoidCallback onPaste;
  final ValueChanged<int> onRemoveExisting;
  final ValueChanged<int> onRemoveNew;

  const _ImagePicker({
    required this.existingUrls,
    required this.newFiles,
    required this.onAddGallery,
    required this.onAddCamera,
    required this.onPaste,
    required this.onRemoveExisting,
    required this.onRemoveNew,
  });

  @override
  Widget build(BuildContext context) {
    final total = existingUrls.length + newFiles.length;
    final isMac = defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.iOS;
    // キーボード貼り付けの案内はWebとデスクトップのみ
    final showHint = kIsWeb ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
    Wrap(
      runSpacing: 8,
      children: [
        ...existingUrls.asMap().entries.map((e) => _Thumb(
          child: GadgetImage(data: e.value, fit: BoxFit.cover),
          onRemove: () => onRemoveExisting(e.key),
        )),
        ...newFiles.asMap().entries.map((e) => _Thumb(
          child: Image.memory(e.value, fit: BoxFit.cover),
          onRemove: () => onRemoveNew(e.key),
        )),
        if (total < 5)
          Stack(
            children: [
              GestureDetector(
                onTap: onAddGallery,
                child: Container(
                  width: 64, height: 64,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade300, width: 2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.add_photo_alternate_outlined, color: Colors.grey),
                ),
              ),
              Positioned(
                bottom: 2, right: 10,
                child: GestureDetector(
                  onTap: onAddCamera,
                  child: Container(
                    width: 24, height: 24,
                    decoration: const BoxDecoration(
                      color: AppColors.accent,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.photo_camera, color: Colors.white, size: 14),
                  ),
                ),
              ),
            ],
          ),
        if (total < 5)
          Tooltip(
            message: 'クリップボードの画像を貼り付け',
            child: GestureDetector(
              onTap: onPaste,
              child: Container(
                width: 64, height: 64,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300, width: 2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('📋', style: TextStyle(fontSize: 18)),
                    SizedBox(height: 2),
                    Text('貼り付け', style: TextStyle(fontSize: 10, color: Colors.grey)),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
        if (showHint && total < 5)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '画像をコピーして ${isMac ? 'Cmd' : 'Ctrl'}+V でも追加できます',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
            ),
          ),
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  final Widget child;
  final VoidCallback onRemove;
  const _Thumb({required this.child, required this.onRemove});

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Container(
        width: 64, height: 64,
        margin: const EdgeInsets.only(right: 8, top: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: const Color(0xFFE8EEFF),
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
      Positioned(
        top: 0, right: 4,
        child: GestureDetector(
          onTap: onRemove,
          child: Container(
            width: 18, height: 18,
            decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
            child: const Icon(Icons.close, color: Colors.white, size: 12),
          ),
        ),
      ),
    ],
  );
}
