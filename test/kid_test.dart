import 'package:blt/utils/appsign.dart';
import 'package:blt/utils/pinyin.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('拼音检索', () {
    final key = SearchKey.of('影视飓风');

    test('汉字直接命中', () {
      expect(key.matches('影视'), isTrue);
      expect(key.matches('飓风'), isTrue);
    });

    test('全拼命中', () {
      expect(key.matches('yingshi'), isTrue);
      expect(key.matches('yingshijufeng'), isTrue);
    });

    test('首字母命中', () {
      expect(key.matches('ysjf'), isTrue);
    });

    test('无关键字不命中', () {
      expect(key.matches('纪录片'), isFalse);
    });

    test('大小写不敏感', () {
      expect(SearchKey.of('Discovery探索频道').matches('DISCOVERY'), isTrue);
    });
  });

  group('App 端签名', () {
    test('带上 appkey / ts / sign', () {
      final signed = appSign({'vmid': 946974, 'ps': 30, 'pn': 1});
      expect(signed['appkey'], isNotEmpty);
      expect(signed['ts'], isA<int>());
      expect(signed['sign'], hasLength(32));
      expect(signed['vmid'], 946974);
    });

    test('参数顺序不影响签名', () {
      // 同一秒内重复调用，签名应当一致（sign 只取决于参数集合）
      final a = appSign({'a': 1, 'b': 2});
      final b = appSign({'b': 2, 'a': 1});
      expect(a['sign'], b['sign']);
    });
  });
}
