import 'dart:io';

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/profile_entity.dart';
import 'package:opennutritracker/core/domain/usecase/create_profile_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/delete_profile_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_profiles_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/update_profile_usecase.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/user_image_storage.dart';
import 'package:opennutritracker/features/profile/presentation/utils/profile_switch_coordinator.dart';
import 'package:opennutritracker/features/today/presentation/bloc/today_cubit.dart';

/// Kilo: Profiles. Switch, add, rename and delete profiles on this phone.
Future<void> showProfilesSheet(BuildContext pageContext) {
  return showKSheet<void>(
    context: pageContext,
    title: 'Profiles',
    scrollable: true,
    builder: (_) => _ProfilesBody(pageContext: pageContext),
  );
}

String _initials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return 'Me';
  if (parts.length == 1) {
    return parts.first
        .substring(0, parts.first.length.clamp(0, 2))
        .toUpperCase();
  }
  return (parts.first[0] + parts.last[0]).toUpperCase();
}

class _ProfilesBody extends StatefulWidget {
  final BuildContext pageContext;

  const _ProfilesBody({required this.pageContext});

  @override
  State<_ProfilesBody> createState() => _ProfilesBodyState();
}

class _ProfilesBodyState extends State<_ProfilesBody> {
  List<ProfileEntity> _profiles = const [];
  final _images = <String, String>{};
  String _activeId = '';
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _profiles.isEmpty;
      _failed = false;
    });
    try {
      final get = locator<GetProfilesUsecase>();
      final profiles = get.getProfiles();
      for (final p in profiles) {
        final rel = p.imagePath;
        if (rel != null) {
          _images[p.id] = await UserImageStorage.absolutePath(rel);
        }
      }
      if (!mounted) return;
      setState(() {
        _profiles = profiles;
        _activeId = get.activeProfileId;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  void _refreshToday() {
    if (locator.isRegistered<TodayCubit>()) locator<TodayCubit>().load();
  }

  Future<void> _switch(ProfileEntity profile) async {
    final page = widget.pageContext;
    Navigator.of(context).pop();
    try {
      await locator<ProfileSwitchCoordinator>().switchTo(page, profile);
      _refreshToday();
    } catch (_) {
      if (page.mounted) showKToast(page, 'Profile not switched. Try again.');
    }
  }

  Future<String?> _askName({String? initial, required String action}) {
    return showKSheet<String>(
      context: context,
      title: action,
      builder: (ctx) => _NameForm(initial: initial, action: action),
    );
  }

  Future<void> _add() async {
    final page = widget.pageContext;
    final name = await _askName(action: 'Add profile');
    if (name == null || !mounted) return;
    Navigator.of(context).pop();
    try {
      final profile = await locator<CreateProfileUsecase>().createProfile(
        name: name,
      );
      if (!page.mounted) return;
      // Switches to the new profile and pushes the onboarding route for it.
      await locator<ProfileSwitchCoordinator>().switchTo(page, profile);
    } catch (_) {
      if (page.mounted) showKToast(page, 'Profile not added. Try again.');
    }
  }

  Future<void> _options(ProfileEntity profile) async {
    final isActive = profile.id == _activeId;
    final action = await showKSheet<String>(
      context: context,
      title: profile.name.isEmpty ? 'Profile' : profile.name,
      builder: (ctx) => KList(
        topRule: true,
        children: [
          KRow(
            title: 'Rename profile',
            lead: const KLeadIcon(KIcons.pencilSimple),
            semanticsId: 'profile-rename',
            onTap: () => Navigator.of(ctx).pop('rename'),
          ),
          if (!isActive && _profiles.length > 1)
            KRow(
              title: 'Delete profile',
              lead: const KLeadIcon(KIcons.trash),
              semanticsId: 'profile-delete',
              titleStyle: KType.body.copyWith(color: ctx.k.over),
              onTap: () => Navigator.of(ctx).pop('delete'),
            ),
        ],
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'rename') await _rename(profile);
    if (action == 'delete') await _delete(profile);
  }

  Future<void> _rename(ProfileEntity profile) async {
    final name = await _askName(
      initial: profile.name,
      action: 'Rename profile',
    );
    if (name == null || name == profile.name || !mounted) return;
    final before = _profiles;
    final renamed = ProfileEntity(
      id: profile.id,
      name: name,
      createdAt: profile.createdAt,
      boxSuffix: profile.boxSuffix,
      imagePath: profile.imagePath,
    );
    // Optimistic: show the new name, roll back if the write fails.
    setState(() {
      _profiles = [for (final p in _profiles) p.id == profile.id ? renamed : p];
    });
    try {
      await locator<UpdateProfileUsecase>().updateProfile(renamed);
      _refreshToday();
      if (mounted) showKToast(context, 'Profile renamed');
    } catch (_) {
      if (!mounted) return;
      setState(() => _profiles = before);
      showKToast(context, 'Profile not renamed. Try again.');
    }
  }

  Future<void> _delete(ProfileEntity profile) async {
    final confirmed = await showKSheet<bool>(
      context: context,
      title: 'Delete ${profile.name.isEmpty ? 'profile' : profile.name}?',
      subtitle: 'Its diary, workouts and goals are deleted from this iPhone.',
      builder: (ctx) => const SizedBox.shrink(),
      primary: Builder(
        builder: (ctx) => KButton.danger(
          'Delete profile',
          block: true,
          semanticsId: 'profile-delete-confirm',
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await locator<DeleteProfileUsecase>().deleteProfile(profile);
      await _load();
      if (mounted) showKToast(context, 'Profile deleted');
    } catch (_) {
      if (mounted) showKToast(context, 'Profile not deleted. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return KLoadSwitch(
      loading: _loading,
      skeleton: const Column(
        children: [KSkeletonRow(), KSkeletonRow(titleWidth: 120)],
      ),
      child: _failed
          ? KErrorState(
              title: 'Profiles did not load',
              text: 'Close this sheet and open it again.',
              onRetry: _load,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                KList(
                  topRule: true,
                  children: [
                    for (final p in _profiles)
                      KRow(
                        lead: KAvatar(
                          initials: _initials(p.name),
                          image: _images[p.id] == null
                              ? null
                              : FileImage(File(_images[p.id]!)),
                          label: p.name,
                        ),
                        title: p.name.isEmpty ? 'Profile' : p.name,
                        sub: p.id == _activeId
                            ? 'This profile'
                            : 'Tap to switch',
                        semanticsId: 'profile-${p.id}',
                        trailing: p.id == _activeId
                            ? Icon(KIcons.check, size: 24, color: k.ink)
                            : null,
                        onTap: p.id == _activeId ? null : () => _switch(p),
                        onLongPress: () => _options(p),
                      ),
                  ],
                ),
                const SizedBox(height: KSpace.s4),
                KButton.tonal(
                  'Add profile',
                  icon: KIcons.userPlus,
                  block: true,
                  semanticsId: 'profile-add',
                  onPressed: _add,
                ),
                const SizedBox(height: KSpace.s4),
                Text(
                  'Each profile has its own diary, workouts and goals.',
                  style: KType.callout.copyWith(color: k.ink2),
                ),
              ],
            ),
    );
  }
}

class _NameForm extends StatefulWidget {
  final String? initial;
  final String action;

  const _NameForm({this.initial, required this.action});

  @override
  State<_NameForm> createState() => _NameFormState();
}

class _NameFormState extends State<_NameForm> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) return;
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KField(
          label: 'Name',
          controller: _controller,
          autofocus: true,
          semanticsId: 'profile-name',
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: KSpace.s4),
        KButton(
          widget.action,
          block: true,
          semanticsId: 'profile-name-confirm',
          onPressed: _controller.text.trim().isEmpty ? null : _submit,
        ),
      ],
    );
  }
}
