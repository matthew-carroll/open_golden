import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

class EcosystemsSection extends StatelessComponent {
  const EcosystemsSection({super.key});

  static const _ecosystems = <_EcosystemItem>[
    _EcosystemItem(
      name: 'Dart',
      detail: 'Flutter · pub.dev',
      logoPath: '/images/ecosystems/dart.svg',
      url: 'https://pub.dev/packages/open_golden',
    ),
    _EcosystemItem(
      name: 'Swift',
      detail: 'SwiftPM',
      logoPath: '/images/ecosystems/swift.svg',
      url: 'https://github.com/matthew-carroll/open_golden/releases',
    ),
    _EcosystemItem(
      name: 'Kotlin',
      detail: 'JVM · Maven Central',
      logoPath: '/images/ecosystems/kotlin.svg',
      url: 'https://central.sonatype.com/artifact/org.opengolden/open-golden',
    ),
    _EcosystemItem(
      name: 'TypeScript',
      detail: 'npm',
      logoPath: '/images/ecosystems/typescript.svg',
      url: 'https://www.npmjs.com/package/open-golden',
    ),
    _EcosystemItem(
      name: 'Python',
      detail: 'PyPI',
      logoPath: '/images/ecosystems/python.svg',
      url: 'https://pypi.org/project/open-golden/',
    ),
    _EcosystemItem(
      name: 'Rust',
      detail: 'crates.io',
      logoPath: '/images/ecosystems/rust.svg',
      url: 'https://crates.io/crates/open-golden',
    ),
    _EcosystemItem(
      name: '.NET',
      detail: 'C# · NuGet',
      logoPath: '/images/ecosystems/dotnet.svg',
      url: 'https://www.nuget.org/packages/OpenGolden',
    ),
  ];

  @override
  Component build(BuildContext context) {
    return section(id: 'packages', classes: 'ecosystems-section', [
      div(classes: 'ecosystems-header', [
        h2(classes: 'section-title', [.text('Supported Platforms')]),
        p(classes: 'section-subtitle', [
          .text(
            'Read and write golden scenes across every major platform. Natively implemented, with minimal dependencies.',
          ),
        ]),
      ]),
      div(classes: 'ecosystems-grid', [
        for (final item in _ecosystems)
          a(
            href: item.url,
            target: Target.blank,
            attributes: {'rel': 'noopener noreferrer'},
            classes: 'ecosystem-card',
            [
              div(classes: 'ecosystem-logo-wrap', [
                img(
                  src: item.logoPath,
                  alt: '${item.name} logo',
                  classes: 'ecosystem-logo',
                ),
              ]),
              span(classes: 'ecosystem-name', [.text(item.name)]),
              span(classes: 'ecosystem-detail', [.text(item.detail)]),
            ],
          ),
      ]),
    ]);
  }
}

class _EcosystemItem {
  const _EcosystemItem({
    required this.name,
    required this.detail,
    required this.logoPath,
    required this.url,
  });

  final String name;
  final String detail;
  final String logoPath;
  final String url;
}
