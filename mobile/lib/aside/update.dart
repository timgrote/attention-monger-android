import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../entities/app_settings.dart';
import 'api.dart';

bool requiresUpgrade(int installed, int available, int minimum) =>
    installed < minimum && available >= minimum;

class UpdateGate extends StatefulWidget {
  const UpdateGate({super.key, required this.settings, required this.child});
  final AppSettings settings;
  final Widget child;

  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate> with WidgetsBindingObserver {
  bool checking = false, requiredUpdate = false, visible = false;
  int? dismissed;
  int? version;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      WidgetsBinding.instance.addObserver(this);
      WidgetsBinding.instance.addPostFrameCallback((_) => check());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didUpdateWidget(UpdateGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.pinepodsApiKey != widget.settings.pinepodsApiKey ||
        oldWidget.settings.pinepodsServer != widget.settings.pinepodsServer) {
      check();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) check();
  }

  Future<int> minimum() async {
    final server = widget.settings.pinepodsServer;
    final key = widget.settings.pinepodsApiKey;
    if (server == null || key == null) return 0;
    final api = AsideApi(server, key, 0);
    try {
      final response = await api
          .request('player/android-update')
          .timeout(const Duration(seconds: 5));
      return response['minimum'] as int;
    } catch (_) {
      return 0;
    } finally {
      api.close();
    }
  }

  Future<void> check({bool install = false}) async {
    if (!mounted || !Platform.isAndroid || checking) return;
    checking = true;
    try {
      final info = await InAppUpdate.checkForUpdate();
      if (info.updateAvailability ==
          UpdateAvailability.developerTriggeredUpdateInProgress) {
        await InAppUpdate.performImmediateUpdate();
        return;
      }
      if (info.updateAvailability != UpdateAvailability.updateAvailable ||
          !info.immediateUpdateAllowed) {
        if (mounted) setState(() => visible = false);
        return;
      }
      final installed = int.parse(
        (await PackageInfo.fromPlatform()).buildNumber,
      );
      final offered = info.availableVersionCode!;
      final block = requiresUpgrade(installed, offered, await minimum());
      if (!mounted) return;
      setState(() {
        requiredUpdate = block;
        version = offered;
        visible = block || dismissed != offered;
      });
      if (install) await InAppUpdate.performImmediateUpdate();
    } catch (_) {
      // Play may be unavailable on offline devices and side-loaded builds.
    } finally {
      checking = false;
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      widget.child,
      if (visible) ...[
        if (requiredUpdate)
          const ModalBarrier(dismissible: false, color: Colors.black87),
        SafeArea(
          child: Align(
            alignment: requiredUpdate ? Alignment.center : Alignment.topCenter,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      requiredUpdate
                          ? 'Update Cleanroom to continue'
                          : 'Cleanroom update available',
                    ),
                    if (!requiredUpdate)
                      TextButton(
                        onPressed: () => setState(() {
                          dismissed = version;
                          visible = false;
                        }),
                        child: const Text('Later'),
                      ),
                    FilledButton(
                      onPressed: () => check(install: true),
                      child: const Text('Update in Google Play'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ],
  );
}
