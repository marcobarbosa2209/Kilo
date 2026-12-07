import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/kilo_locator.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:opennutritracker/features/settings/domain/export_import_failure.dart';
import 'package:opennutritracker/features/settings/domain/usecase/export_data_usecase.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/export_import_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/settings_bloc.dart';

/// Kilo: export the data as JSON or CSV, or import it from a file. Uses
/// ONT's export and import.
class ExportScreen extends StatefulWidget {
  const ExportScreen({super.key});

  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends State<ExportScreen> {
  final _bloc = locator<ExportImportBloc>();
  ExportFormat _format = ExportFormat.json;
  bool _importing = false;
  ExportImportFailureReason? _error;

  @override
  void initState() {
    super.initState();
    _bloc.add(ResetExportImportStateEvent());
  }

  @override
  void dispose() {
    _bloc.close();
    super.dispose();
  }

  void _run(bool import) {
    setState(() {
      _importing = import;
      _error = null;
    });
    _bloc.add(
      import
          ? ImportDataEvent(format: _format)
          : ExportDataEvent(format: _format),
    );
  }

  void _onState(BuildContext context, ExportImportState state) {
    if (state is ExportImportSuccess) {
      if (_importing) {
        // A restore can replace goals, diary and settings: reload them.
        refreshAfterFoodWrite(locator);
        locator<SettingsBloc>().add(LoadSettingsEvent());
        locator<ProfileBloc>().add(LoadProfileEvent());
      }
      showKToast(context, _importing ? 'Data imported' : 'Data exported');
      _bloc.add(ResetExportImportStateEvent());
    } else if (state is ExportImportError) {
      setState(() => _error = state.reason);
    }
  }

  String _errorText(ExportImportFailureReason r) => switch (r) {
    ExportImportFailureReason.unreadableOrWrongFormat =>
      'That file is not a Kilo export. Choose a file you exported from '
          'the same format.',
    ExportImportFailureReason.writeFailed =>
      'The file could not be saved. Choose a folder this iPhone can write '
          'to, then try again.',
    _ => 'The ${_importing ? 'import' : 'export'} did not finish. Try again.',
  };

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return BlocConsumer<ExportImportBloc, ExportImportState>(
      bloc: _bloc,
      listener: _onState,
      builder: (context, state) {
        final busy = state is ExportImportLoadingState;
        return KPage(
          topBar: const KTopBar(),
          gap: KSpace.s6,
          actionBar: KActionBar(
            stacked: true,
            children: [
              KButton(
                _format == ExportFormat.json
                    ? 'Export as JSON'
                    : 'Export as CSV',
                block: true,
                semanticsId: 'export-run',
                onPressed: busy ? null : () => _run(false),
              ),
              KButton.neutral(
                'Import from file',
                block: true,
                semanticsId: 'export-import',
                onPressed: busy ? null : () => _run(true),
              ),
            ],
          ),
          children: [
            const KScreenTitle(
              'Export data',
              label: 'JSON or CSV, as a zip file.',
            ),
            KSegmented<ExportFormat>(
              semanticsId: 'export-format',
              options: const [
                (ExportFormat.json, 'JSON'),
                (ExportFormat.csv, 'CSV'),
              ],
              selected: _format,
              onChanged: (v) => setState(() {
                _format = v;
                _error = null;
              }),
            ),
            KCascade(
              gap: KSpace.s4,
              children: [
                if (busy)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _importing ? 'Importing' : 'Exporting',
                        style: KType.body.copyWith(color: k.ink2),
                      ),
                      const SizedBox(height: KSpace.s2),
                      const KSkeleton(height: KSize.barH, radius: KRadius.full),
                    ],
                  ),
                if (_error != null && !busy) ...[
                  KBanner(_errorText(_error!), over: true),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: KButton.tonal(
                      'Try again',
                      onPressed: () => _run(_importing),
                    ),
                  ),
                ],
                Text(
                  _format == ExportFormat.json
                      ? 'JSON is the full backup. It keeps your diary, '
                            'workouts, recipes, favourites and goals, and '
                            'restores them on import.'
                      : 'CSV opens in a spreadsheet. It keeps your activity, '
                            'meal log and tracked days. Recipes and '
                            'favourites are JSON only.',
                  style: KType.callout.copyWith(color: k.ink2),
                ),
                Text(
                  'Kilo does not use a cloud service for this. The file goes '
                  'where you save it.',
                  style: KType.callout.copyWith(color: k.ink2),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
