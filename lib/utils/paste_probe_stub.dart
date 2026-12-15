// Web以外では何もしない。

void installPasteProbe() {}

/// 直前のpasteイベントに画像ファイルが含まれていたか（Web以外は常にfalse）
bool get lastPasteHasImage => false;
