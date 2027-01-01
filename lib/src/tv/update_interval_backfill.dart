import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/ui/subs/tv/web_import_page_tv.dart';
import 'package:drift/drift.dart';

/// 电视上把「更新周期」为空的订阅补成和「用手机添加订阅」新导入的一样（每天一次）。
///
/// 早先版本在电视上导入的订阅不写周期，周期为空就从不自动更新；电视上又没有改周期的入口，
/// 这些订阅会一直停在导入那天的内容。电视上的订阅只能经这个导入页加进来，所以电视上
/// 周期为空只会是这种情况，每次启动补一遍不会改掉用户的选择。手机和桌面上周期为空是
/// 用户在编辑页选的「不自动更新」，不动。
Future<void> fillMissingUpdateInterval(ProfileRepository repository, {required bool isTv}) async {
  if (!isTv) return;
  for (final profile in repository.getProfiles()) {
    if (profile.autoUpdateInterval != null) continue;
    await repository.updateProfile(
      profile.copyWith(autoUpdateInterval: const Value(WebImportPageTv.defaultAutoUpdateMinutes)),
    );
  }
}
