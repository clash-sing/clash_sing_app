import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('编辑页从哪里来：extra 决定「保存后的更新失败弹不弹提示条」和「要不要滚到证书那一节」', () {
    // 别处进来（深链、主页）：两样都不是
    for (final extra in [null, 'something-else', 42]) {
      expect(AppRouter.editSubOrigin(extra), (fromSubscriptionsPage: false, focusCertificate: false), reason: '$extra');
    }
    expect(
      AppRouter.editSubOrigin(AppRouter.fromSubscriptionsPage),
      (fromSubscriptionsPage: true, focusCertificate: false),
    );
    // 为证书来的也是从订阅页来的：少了这一半，保存后的更新失败会多弹一条提示条
    expect(
      AppRouter.editSubOrigin(AppRouter.fromSubscriptionsPageCertificate),
      (fromSubscriptionsPage: true, focusCertificate: true),
    );
  });
}
