import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

class Footer extends StatelessComponent {
  const Footer({super.key});

  @override
  Component build(BuildContext context) {
    return footer(classes: 'site-footer', [
      div(classes: 'footer-inner', [
        div(classes: 'footer-top', [
          div(classes: 'footer-brand-col', [
            a(href: '/', classes: 'brand-link', [
              img(
                src: '/images/opengolden-logo.svg',
                alt: 'OpenGolden',
                classes: 'brand-mark',
              ),
              span([
                .text('Open'),
                span(classes: 'brand-wordmark-gold', [.text('Golden')]),
              ]),
            ]),
            p(classes: 'footer-tagline', [
              .text('An open standard for golden test screenshots.'),
            ]),
            p(classes: 'footer-license', [
              .text('Dual-licensed under '),
              a(
                href: 'https://github.com/matthew-carroll/open_golden/blob/main/LICENSE-MIT',
                target: Target.blank,
                attributes: {'rel': 'noopener noreferrer'},
                [.text('MIT')],
              ),
              .text(' or '),
              a(
                href: 'https://github.com/matthew-carroll/open_golden/blob/main/LICENSE-APACHE',
                target: Target.blank,
                attributes: {'rel': 'noopener noreferrer'},
                [.text('Apache-2.0')],
              ),
              .text('.'),
            ]),
          ]),

          div(classes: 'footer-links-columns', [
            div(classes: 'footer-col footer-col-protocol', [
              h3(classes: 'footer-col-title', [.text('Protocol')]),
              ul(classes: 'footer-link-list', [
                _externalLink(
                  'Specification',
                  'https://github.com/matthew-carroll/open_golden/blob/main/spec/SPEC.md',
                ),
                _externalLink(
                  'JSON Schema',
                  'https://github.com/matthew-carroll/open_golden/blob/main/spec/schema/v0.1/opengolden.schema.json',
                ),
                _externalLink(
                  'Conformance Suite',
                  'https://github.com/matthew-carroll/open_golden/tree/main/conformance',
                ),
                _externalLink(
                  'Changelog',
                  'https://github.com/matthew-carroll/open_golden/blob/main/spec/CHANGELOG.md',
                ),
              ]),
            ]),

            div(classes: 'footer-col footer-col-packages', [
              h3(classes: 'footer-col-title', [.text('Packages')]),
              ul(classes: 'footer-link-list', [
                _externalLink('Dart · pub.dev', 'https://pub.dev/packages/open_golden'),
                _externalLink(
                  'Swift · SwiftPM',
                  'https://github.com/matthew-carroll/open_golden/releases',
                ),
                _externalLink(
                  'Kotlin · Maven Central',
                  'https://central.sonatype.com/artifact/org.opengolden/open-golden',
                ),
                _externalLink(
                  'TypeScript · npm',
                  'https://www.npmjs.com/package/open-golden',
                ),
                _externalLink(
                  'Python · PyPI',
                  'https://pypi.org/project/open-golden/',
                ),
                _externalLink(
                  'Rust · crates.io',
                  'https://crates.io/crates/open-golden',
                ),
                _externalLink(
                  '.NET · NuGet',
                  'https://www.nuget.org/packages/OpenGolden',
                ),
              ]),
            ]),

            div(classes: 'footer-col footer-col-project', [
              h3(classes: 'footer-col-title', [.text('Project')]),
              ul(classes: 'footer-link-list', [
                _externalLink(
                  'GitHub Repository',
                  'https://github.com/matthew-carroll/open_golden',
                ),
                _externalLink(
                  'Releases',
                  'https://github.com/matthew-carroll/open_golden/releases',
                ),
                _externalLink(
                  'Report an Issue',
                  'https://github.com/matthew-carroll/open_golden/issues',
                ),
                _externalLink(
                  'Sponsor on GitHub',
                  'https://github.com/sponsors/matthew-carroll',
                ),
              ]),
            ]),
          ]),
        ]),

        div(classes: 'footer-bottom', [
          span(classes: 'footer-copyright', [
            .text('© Matthew Carroll. A free and open protocol.'),
          ]),
          div(classes: 'footer-bottom-links', [
            a(
              href: 'https://github.com/matthew-carroll/open_golden',
              target: Target.blank,
              attributes: {'rel': 'noopener noreferrer'},
              [.text('GitHub')],
            ),
            a(
              href: 'https://github.com/sponsors/matthew-carroll',
              target: Target.blank,
              attributes: {'rel': 'noopener noreferrer'},
              [.text('♡ Sponsor')],
            ),
          ]),
        ]),
      ]),
    ]);
  }

  static Component _externalLink(String label, String url) {
    return li([
      a(
        href: url,
        target: Target.blank,
        attributes: {'rel': 'noopener noreferrer'},
        [.text(label)],
      ),
    ]);
  }
}
