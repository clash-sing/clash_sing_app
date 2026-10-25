import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(ProfileStorage.mockInit);

  test('构造时读取本地订阅 id 列表', () {
    final cubit = SubsCubit();
    addTearDown(cubit.close);

    expect(cubit.state.profileIds, ProfileStorage().getProfileIds());
  });

  test('reload 重新读取列表', () {
    final cubit = SubsCubit();
    addTearDown(cubit.close);

    cubit.reload();

    expect(cubit.state.profileIds, ProfileStorage().getProfileIds());
  });
}
