import 'dart:io' as io;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/utils/input_formatter.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'package:clash_sing_app/src/blocs/subscription/add_subscription_cubit.dart';

class SubscriptionPageMobile extends StatefulWidget {
  final int? profileId;
  const SubscriptionPageMobile({required this.profileId, super.key});
  @override
  State<SubscriptionPageMobile> createState() => _SubscriptionPageMobileState();
}

class _SubscriptionPageMobileState extends State<SubscriptionPageMobile> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _controllerName = TextEditingController();
  final TextEditingController _controllerSubscriptionLink = TextEditingController();
  final TextEditingController _controllerInterval = TextEditingController(text: '1440');

  /// 是否显示扫码标 UI
  bool showScanner = false;
  Profile? _profile;

  @override
  void initState() {
    super.initState();
    if (widget.profileId != null) {
      _profile = ProfileStorage().getProfile(widget.profileId!);
    }
    if (_profile != null) {
      _controllerName.text = _profile!.name;
      _controllerInterval.text = _profile!.typed.autoUpdateInterval?.toString() ?? '';
      _controllerSubscriptionLink.text = _profile!.typed.subscribeUrl ?? '';
    }

    _controllerInterval.addListener(() {
      if (_controllerInterval.text == '0') {
        _controllerInterval.text = '';
      }
      setState(() {});
    });
    _controllerSubscriptionLink.addListener(() {
      setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AddSubscriptionCubit>();
    final state = context.watch<AddSubscriptionCubit>().state;
    return Stack(
      children: [
        _buildForm(state, cubit),
        showScanner
            ? PopScope(
                canPop: false,
                onPopInvokedWithResult: (didPop, result) {
                  showScanner = false;
                  setState(() {});
                },
                child: MobileScanner(
                  tapToFocus: true,
                  onDetect: (barcodes) {
                    if (barcodes.barcodes.isNotEmpty) {
                      _controllerSubscriptionLink.text = barcodes.barcodes.first.displayValue ?? '';
                    }
                    showScanner = false;
                    setState(() {});
                  },
                ),
              )
            : SizedBox.shrink(),
        Offstage(
          offstage: !state.isLoading,
          child: GestureDetector(
            onTap: () {},
            child: Container(
              color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.5),
              alignment: Alignment.center,
              child: CircularProgressIndicator(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildForm(AddSubscriptionState state, AddSubscriptionCubit cubit) {
    return Scaffold(
      appBar: AppBar(
        title: widget.profileId == null
            ? Text(S.of(context).addSubscription)
            : Text(S.of(context).editSubscription),
        actions: [
          IconButton(
            icon: widget.profileId == null
                ? const Icon(Icons.file_download)
                : const Icon(Icons.save),
            onPressed: state.isLoading
                ? null
                : () async {
                    if (_formKey.currentState?.validate() != true) return;
                    _formKey.currentState?.save();
                    late final SaveResult saveResult;
                    if (_profile != null) {
                      saveResult = cubit.updateProfile(_profile!);
                    } else {
                      saveResult = await cubit.saveSubscription();
                    }
                    if (mounted) {
                      if (saveResult.isSuccess) {
                        Navigator.pop(context);
                      } else if (saveResult.errorMsg?.isNotEmpty == true) {
                        SnackBarUtil.showError(saveResult.errorMsg!);
                      }
                    }
                  },
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              spacing: 16.0,
              children: [
                TextFormField(
                  // subscription link
                  controller: _controllerSubscriptionLink,
                  enabled: _profile?.typed.type != ProfileType.local,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(),
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    labelText: S.of(context).subscriptionLink,
                    hintText: S.of(context).addSubscriptionLinkHint,
                  ),
                  onSaved: (value) => cubit.updateLink(value!),
                  validator: (value) => cubit.validateLink(
                    value,
                    S.of(context).pleaseEnterSubscriptionLink,
                    S.of(context).subscriptionLinkError,
                  ),
                ),
                TextFormField(
                  // subscription name
                  controller: _controllerName,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(),
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    labelText: S.of(context).subscriptionName,
                    hintText: S.of(context).optionalInput,
                  ),
                  onSaved: (value) => cubit.updateName(value),
                ),
                TextFormField(
                  // update interval
                  controller: _controllerInterval,
                  keyboardType: TextInputType.number,
                  inputFormatters: [DigitOnlyFormatter()],
                  readOnly: ProfileService.parseSubscribeLink(
                    _controllerSubscriptionLink.text,
                  ).isScheme('file'),
                  enabled: _profile?.typed.type != ProfileType.local,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(),
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    labelText: S.of(context).updateInterval,
                    hintText: S.of(context).disabled,
                    suffixText: _controllerInterval.text.isNotEmpty ? S.of(context).minutes : null,
                  ),
                  onSaved: (value) => cubit.updateInterval(int.tryParse(value ?? '0')),
                  validator: (value) =>
                      cubit.validateInterval(value, S.of(context).updateIntervalError),
                ),
                ElevatedButton(
                  // from local file
                  style: ElevatedButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4.0)),
                  ),
                  onPressed: widget.profileId != null
                      ? null
                      : () async {
                          PlatformFile? result = await FilePicker.pickFile(
                            type: FileType.custom,
                            allowedExtensions:
                                FlutterSingBoxConstants.localSubscriptionFileExtensions,
                          );
                          if (result != null) {
                            final path = result.path!;
                            _controllerInterval.text = '';
                            // 归一化为规范 file URI，正确编码 # / 空格 / 中文等字符
                            _controllerSubscriptionLink.text = Uri.file(path).toString();
                          }
                        },
                  child: Row(
                    children: [
                      Icon(Icons.folder),
                      SizedBox(width: 8.0),
                      Text(S.of(context).selectFile),
                    ],
                  ),
                ),
                if (io.Platform.isAndroid || io.Platform.isIOS)
                  ElevatedButton(
                    // scan qr code
                    style: ElevatedButton.styleFrom(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4.0)),
                    ),
                    onPressed: _profile?.typed.type == ProfileType.local
                        ? null
                        : () {
                            setState(() {
                              showScanner = true;
                            });
                          },
                    child: Row(
                      children: [
                        Icon(Icons.qr_code),
                        SizedBox(width: 8.0),
                        Text(S.of(context).scanQRCode),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _controllerName.dispose();
    _controllerSubscriptionLink.dispose();
    _controllerInterval.dispose();
    super.dispose();
  }
}
