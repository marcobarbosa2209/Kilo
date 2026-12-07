import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/log_food/presentation/local_photo.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/presentation/exercise_media.dart';

/// Add his own exercise to the library. Pops the saved [Exercise].
class CreateExerciseScreen extends StatefulWidget {
  const CreateExerciseScreen({super.key});

  @override
  State<CreateExerciseScreen> createState() => _CreateExerciseScreenState();
}

class _CreateExerciseScreenState extends State<CreateExerciseScreen> {
  static const _equipment = [
    'Barbell',
    'Dumbbell',
    'Cable',
    'Machine',
    'Body weight',
    'Kettlebell',
    'Band',
    'Other',
  ];

  final TrainRepository _repo = locator<TrainRepository>();
  final _name = TextEditingController();
  final _muscle = TextEditingController();
  final _notes = TextEditingController();
  final String _id = 'own-${IdGenerator.getUniqueID()}';
  String _bodyPart = exerciseBodyParts.first;
  String _equipmentValue = _equipment.first;
  String? _photoPath; // picked file, imported on save
  bool _saving = false;
  bool _showError = false;

  @override
  void dispose() {
    _name.dispose();
    _muscle.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _photo() async {
    final choice = await showKSheet<String>(
      context: context,
      title: 'Exercise photo',
      subtitle: 'Saved small, about 60 KB. It stays on this phone.',
      builder: (ctx) => KList(
        topRule: true,
        children: [
          KRow(
            lead: const KLeadIcon(KIcons.camera),
            title: 'Take photo',
            semanticsId: 'create-exercise-photo-take',
            onTap: () => Navigator.of(ctx).pop('camera'),
          ),
          KRow(
            lead: const KLeadIcon(KIcons.image),
            title: 'Choose from library',
            semanticsId: 'create-exercise-photo-library',
            onTap: () => Navigator.of(ctx).pop('gallery'),
          ),
          if (_photoPath != null)
            KRow(
              lead: const KLeadIcon(KIcons.trash),
              title: 'Remove photo',
              semanticsId: 'create-exercise-photo-remove',
              onTap: () => Navigator.of(ctx).pop('remove'),
            ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'remove') {
      setState(() => _photoPath = null);
      return;
    }
    try {
      final picked = await ImagePicker().pickImage(
        source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
      );
      if (picked != null && mounted) setState(() => _photoPath = picked.path);
    } catch (_) {
      if (mounted) showKToast(context, 'Photo not added. Try again.');
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _showError = true);
      return;
    }
    setState(() => _saving = true);
    try {
      String? slug;
      final path = _photoPath;
      if (path != null) {
        try {
          slug = await LocalPhoto.import(_id, path);
        } catch (_) {
          slug = null; // the exercise still saves, without its photo
        }
      }
      final muscle = _muscle.text.trim();
      final notes = _notes.text.trim();
      final made = await _repo.saveOwnExercise(
        id: _id,
        name: name,
        bodyPart: _bodyPart,
        equipment: _equipmentValue.toLowerCase(),
        mainMuscle: muscle.isEmpty ? null : muscle.toLowerCase(),
        notes: notes.isEmpty ? null : notes,
        localImagePath: slug,
      );
      if (!mounted) return;
      showKToast(context, 'Exercise saved');
      Navigator.of(context).pop(made);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showKToast(context, 'Exercise not saved. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final photo = _photoPath == null ? null : FileImage(File(_photoPath!));
    return KPage(
      topBar: const KTopBar(),
      gap: KSpace.s6,
      actionBar: KActionBar(
        children: [
          KButton(
            'Save exercise',
            semanticsId: 'create-exercise-save',
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
      children: [
        const KScreenTitle('Create exercise'),
        KCascade(
          gap: KSpace.s6,
          revealKey: 'create-exercise',
          children: [
            KField(
              label: 'Name',
              hint: 'Name this exercise',
              controller: _name,
              semanticsId: 'create-exercise-name',
              error: _showError && _name.text.trim().isEmpty
                  ? 'Give the exercise a name.'
                  : null,
              onChanged: (_) {
                if (_showError) setState(() {});
              },
            ),
            _Group(
              label: 'Body part',
              child: Wrap(
                spacing: KSpace.s2,
                children: [
                  for (final part in exerciseBodyParts)
                    KChip(
                      label: Exercise.capitalise(part),
                      selected: _bodyPart == part,
                      onChanged: (_) => setState(() => _bodyPart = part),
                    ),
                ],
              ),
            ),
            _Group(
              label: 'Equipment',
              child: Wrap(
                spacing: KSpace.s2,
                children: [
                  for (final item in _equipment)
                    KChip(
                      label: item,
                      selected: _equipmentValue == item,
                      onChanged: (_) => setState(() => _equipmentValue = item),
                    ),
                ],
              ),
            ),
            KField(
              label: 'Main muscle (optional)',
              hint: 'For example, upper back',
              controller: _muscle,
              semanticsId: 'create-exercise-muscle',
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KPhoto(
                  image: photo,
                  addLabel: 'Add photo',
                  semanticsLabel: photo == null
                      ? 'Add a photo of this exercise'
                      : 'Change the photo of this exercise',
                  onTap: _photo,
                ),
                const SizedBox(width: KSpace.s4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Photo (optional)',
                        style: KType.headline.copyWith(color: k.ink),
                      ),
                      const SizedBox(height: KSpace.s1),
                      Text(
                        'A still of you or the machine, so you know it at a '
                        'glance.',
                        style: KType.callout.copyWith(color: k.ink2),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            KField(
              label: 'Notes (optional)',
              hint: 'How you do it',
              controller: _notes,
              maxLines: 4,
              semanticsId: 'create-exercise-notes',
            ),
            Text(
              'Your own exercises have no animation.',
              style: KType.callout.copyWith(color: k.ink2),
            ),
          ],
        ),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  final String label;
  final Widget child;

  const _Group({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: KType.callout.copyWith(color: context.k.ink2)),
        const SizedBox(height: KSpace.s1),
        child,
      ],
    );
  }
}
