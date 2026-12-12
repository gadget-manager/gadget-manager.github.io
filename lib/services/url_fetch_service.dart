// lib/services/url_fetch_service.dart

import 'package:http/http.dart' as http;

class ProductInfo {
  final String? name;
  final String? imageUrl;
  final int? price;
  final bool isAmazon;
  final String? asin; // Amazon商品識別コード（10桁）。isAmazon時のみ設定され得る。

  ProductInfo({
    this.name,
    this.imageUrl,
    this.price,
    this.isAmazon = false,
    this.asin,
  });
}

class UrlFetchService {
  static bool isAmazonUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('amazon.co.jp') ||
        lower.contains('amazon.com') ||
        lower.contains('amzn.to') ||
        lower.contains('amzn.asia');
  }

  // Amazon商品URLに必ず含まれる10桁のASIN（例: /dp/B0XXXXXXXX/?ref=... など）を、
  // 大文字小文字やクエリパラメータの有無によらず柔軟に抽出する。
  // 短縮URL（amzn.to等）はリダイレクト前のためASINを含まず、その場合はnullを返す。
  static String? extractAsin(String url) {
    // 1) パス形式: /dp/, /gp/product/, /gp/aw/d/, /ASIN/, /product/ の直後の10桁コード
    final pathMatch = RegExp(
      r'/(?:dp|gp/product|gp/aw/d|ASIN|product)/([A-Z0-9]{10})',
      caseSensitive: false,
    ).firstMatch(url);
    if (pathMatch != null) return pathMatch.group(1)!.toUpperCase();

    // 2) クエリパラメータ形式: ?asin=XXXXXXXXXX / &ASIN=XXXXXXXXXX
    final queryMatch = RegExp(
      r'[?&]asin=([A-Z0-9]{10})',
      caseSensitive: false,
    ).firstMatch(url);
    if (queryMatch != null) return queryMatch.group(1)!.toUpperCase();

    return null;
  }

  // Amazonの商品ページ（HTML）は自動スクレイピングをブロックしているためアクセスしないが、
  // 商品画像CDN（アフィリエイト用の画像埋め込みで長年公開利用されているエンドポイント）は
  // ASINキーで直接参照可能。タイトル・価格はここからは取得できない。
  static String amazonThumbnailUrl(String asin) =>
      'https://images-na.ssl-images-amazon.com/images/P/$asin.01._SCLZZZZZZZ_.jpg';

  static Future<ProductInfo> fetch(String url) async {
    if (isAmazonUrl(url)) {
      // Amazonは商品ページへの外部からの直接スクレイピングを検知・ブロックするため、
      // 商品ページへのWebアクセス（HTTPリクエスト）は行わずURL文字列からASINのみを安全に抽出する。
      final asin = extractAsin(url);
      // ignore: avoid_print
      print('[UrlFetchService] Amazon URL detected. ASIN=$asin '
          '(将来的な外部API連携のために保持)');
      return ProductInfo(
        isAmazon: true,
        asin: asin,
        imageUrl: asin != null ? amazonThumbnailUrl(asin) : null,
      );
    }

    try {
      final uri = Uri.parse(url);
      final response = await http.get(uri, headers: {
        'User-Agent':
            'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 '
            '(KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
        'Accept':
            'text/html,application/xhtml+xml,application/xml;q=0.9,image/webp,*/*;q=0.8',
        'Accept-Language': 'ja-JP,ja;q=0.9,en;q=0.8',
      }).timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) return ProductInfo();

      final body = response.body;

      // CAPTCHA / bot check
      if (body.toLowerCase().contains('captcha') && body.length < 50000) {
        return ProductInfo();
      }

      // ─── 汎用パース（Yahoo!ショッピング・楽天市場など）────────────
      final name = _getMeta(body, 'og:title');
      final imageUrl = _getMeta(body, 'og:image');
      final price = _parseYen(body);

      return ProductInfo(name: name, imageUrl: imageUrl, price: price);
    } catch (_) {
      return ProductInfo();
    }
  }

  // og: メタタグ取得（property/content の順序どちらでも対応）
  static String? _getMeta(String body, String property) {
    final esc = RegExp.escape(property);
    // property → content（ダブルクォート）
    var m = RegExp(
      'property="$esc"[^>]+content="([^"]+)"',
      caseSensitive: false,
    ).firstMatch(body);
    if (m != null) return m.group(1)?.trim();
    // content → property（ダブルクォート）
    m = RegExp(
      'content="([^"]+)"[^>]+property="$esc"',
      caseSensitive: false,
    ).firstMatch(body);
    return m?.group(1)?.trim();
  }

  static int? _parseYen(String body) {
    final m = RegExp(r'[¥￥]\s*([\d,]+)').firstMatch(body);
    if (m == null) return null;
    return int.tryParse(m.group(1)!.replaceAll(',', ''));
  }
}
