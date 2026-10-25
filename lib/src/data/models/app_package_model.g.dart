// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_package_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

AppPackageModel _$AppPackageModelFromJson(Map<String, dynamic> json) =>
    AppPackageModel(
      appName: json['appName'] as String,
      packageName: json['packageName'] as String,
      firstInstallTime: (json['firstInstallTime'] as num).toInt(),
      isSystemApp: json['isSystemApp'] as bool,
    );

Map<String, dynamic> _$AppPackageModelToJson(AppPackageModel instance) =>
    <String, dynamic>{
      'appName': instance.appName,
      'packageName': instance.packageName,
      'firstInstallTime': instance.firstInstallTime,
      'isSystemApp': instance.isSystemApp,
    };
