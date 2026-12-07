import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/safe_url_launcher.dart';
import 'package:package_info_plus/package_info_plus.dart';

const _forkUrl = 'https://github.com/marcobarbosa2209/OpenNutriTracker';
const _upstreamUrl = 'https://github.com/simonoppowa/OpenNutriTracker';
const _exerciseUrl = 'https://github.com/hasaneyldrm/exercises-dataset';
const _gymVisualUrl = 'https://gymvisual.com/';

bool _licencesRegistered = false;

/// Adds the licences of the fonts and icons Kilo ships to Flutter's licence
/// page. Safe to call more than once.
void registerKiloLicences() {
  if (_licencesRegistered) return;
  _licencesRegistered = true;
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(
      ['Archivo', 'Archivo Narrow'],
      'Archivo and Archivo Narrow are licensed under the SIL Open Font '
      'License, Version 1.1.\n\n'
      'Copyright the Archivo Project Authors.\n\n'
      'The fonts are bundled unchanged. The licence permits use, study, '
      'copying, merging, embedding, modifying and redistribution of the '
      'fonts, provided they are not sold by themselves and the copyright '
      'notice and this licence stay with them. The full text is at '
      'https://openfontlicense.org.',
    );
    try {
      final text = await rootBundle.loadString(
        'assets/fonts/kilo/phosphor/LICENSE',
      );
      yield LicenseEntryWithLineBreaks(['Phosphor Icons'], text);
    } catch (_) {
      // The notice is best effort: the licence page still opens without it.
    }
  });
}

/// Kilo: About. Name, version, the GPL notice and the credits the data and
/// media licences ask for.
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  PackageInfo? _info;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    registerKiloLicences();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        _info = info;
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

  Future<void> _open(String url) async {
    final ok = await tryLaunchExternalUrl(url);
    if (!ok && mounted) showKToast(context, 'The link did not open.');
  }

  Widget _link(String title, String sub, String url, String id) => KRow(
    title: title,
    sub: sub,
    semanticsId: id,
    trailing: Icon(KIcons.arrowSquareOut, size: 24, color: context.k.ink3),
    onTap: () => _open(url),
  );

  Widget _credit(String title, String sub) => KRow(title: title, sub: sub);

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final info = _info;
    return KPage(
      topBar: const KTopBar(),
      gap: KSpace.s6,
      children: [
        KLoadSwitch(
          loading: _loading,
          skeleton: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              KSkeleton.line(width: 120, height: 22),
              SizedBox(height: KSpace.s2),
              KSkeleton.line(width: 80),
            ],
          ),
          child: _failed
              ? KErrorState(
                  title: 'Version did not load',
                  text: 'Try again.',
                  onRetry: _load,
                )
              : KScreenTitle(
                  'Kilo',
                  label: info == null
                      ? null
                      : 'Version ${info.version} (${info.buildNumber})',
                ),
        ),
        KCascade(
          gap: KSpace.s6,
          children: [
            Text(
              'Kilo is a food and gym diary for one person. It stays on this '
              'iPhone unless you turn on sync.',
              style: KType.body.copyWith(color: k.ink),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const KSectionHead('Source code'),
                KList(
                  children: [
                    KRow(
                      title: 'Based on OpenNutriTracker',
                      sub: 'GPL-3.0. The source stays available to you.',
                    ),
                    _link(
                      'Kilo source code',
                      'github.com/marcobarbosa2209/OpenNutriTracker',
                      _forkUrl,
                      'about-fork',
                    ),
                    _link(
                      'OpenNutriTracker',
                      'github.com/simonoppowa/OpenNutriTracker',
                      _upstreamUrl,
                      'about-upstream',
                    ),
                  ],
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const KSectionHead('Credits'),
                KList(
                  children: [
                    _credit(
                      'Open Food Facts',
                      'Food data under ODbL. Photos under CC BY-SA.',
                    ),
                    _credit('USDA FoodData Central', 'Food data, CC0.'),
                    _credit(
                      'BLS 4.0, Max Rubner-Institut',
                      'German food table, CC BY 4.0.',
                    ),
                    _link(
                      'Exercise dataset',
                      'Data and text under MIT. github.com/hasaneyldrm/'
                          'exercises-dataset',
                      _exerciseUrl,
                      'about-exercises',
                    ),
                    _link(
                      '© Gym visual',
                      'Exercise images. https://gymvisual.com/',
                      _gymVisualUrl,
                      'about-gymvisual',
                    ),
                    _credit(
                      'Archivo and Archivo Narrow',
                      'Fonts under the SIL Open Font License.',
                    ),
                    _credit('Phosphor Icons', 'Icons under MIT.'),
                  ],
                ),
              ],
            ),
            KList(
              topRule: true,
              children: [
                KRow(
                  title: 'Licences',
                  sub: 'Every package Kilo uses',
                  chevron: true,
                  semanticsId: 'about-licences',
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: 'Kilo',
                    applicationVersion: info?.version,
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
