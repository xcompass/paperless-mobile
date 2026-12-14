import 'package:flutter/material.dart';
import 'package:paperless_mobile/core/extensions/context_extensions.dart';
import 'package:paperless_mobile/core/store/bloc/global_settings_builder.dart';
import 'package:paperless_mobile/core/store/slices/global_settings.dart';
import 'package:paperless_mobile/features/settings/model/scanner_engine.dart';
import 'package:paperless_mobile/features/settings/view/widgets/radio_settings_dialog.dart';
import 'package:paperless_mobile/generated/l10n/app_localizations.dart';

/// Lets the user choose which camera scanner opens when scanning documents.
class ScannerEngineSetting extends StatelessWidget {
  const ScannerEngineSetting({super.key});

  @override
  Widget build(BuildContext context) {
    final localStore = context.localStore;
    return GlobalSettingsBuilder(
      builder: (context, settings) => ListTile(
        title: Text(S.of(context)!.documentScanner),
        subtitle: Text(_label(context, settings.scannerEngine)),
        onTap: () async {
          final selectedValue = await showDialog<ScannerEngine>(
            useRootNavigator: false,
            context: context,
            builder: (context) => RadioSettingsDialog<ScannerEngine>(
              titleText: S.of(context)!.documentScanner,
              options: [
                for (final engine in ScannerEngine.values)
                  RadioOption(value: engine, label: _label(context, engine)),
              ],
              initialValue: settings.scannerEngine,
            ),
          );
          if (selectedValue != null) {
            localStore.updateGlobalSettings(
              (state) => state.copyWith(scannerEngine: selectedValue),
            );
          }
        },
      ),
    );
  }

  String _label(BuildContext context, ScannerEngine engine) {
    return switch (engine) {
      ScannerEngine.cunning => S.of(context)!.scannerEngineCunning,
      ScannerEngine.opencv => S.of(context)!.scannerEngineOpenCv,
    };
  }
}
