## 改了什么

<!-- 一两句说明改动和原因。修复某个 issue 的，写上它的编号，如 #12。 -->

## 怎么验证的

<!-- 在哪个平台、哪个版本上，做了什么操作，看到了什么结果。只跑了测试的，写跑了哪些。界面改动请附改前改后的截图。 -->

## 提交前检查

- [ ] 分支基于 `develop`，PR 也提到 `develop`
- [ ] `flutter analyze` 没有新增问题
- [ ] `flutter test` 通过
- [ ] 改了 `@JsonSerializable` 注解或 drift 表定义的，已运行 `dart run build_runner build`，生成的 `*.g.dart` 一起提交
- [ ] 改了 `lib/l10n/*.arb` 的，已运行 `flutter gen-l10n`，`lib/generated/` 一起提交
- [ ] `pubspec.yaml` 里指向本地插件源码的 `dependency_overrides` 没有启用
- [ ] 代码、截图和日志里没有订阅链接、节点地址、token 等个人信息
