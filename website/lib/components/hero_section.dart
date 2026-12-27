import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'hero_glass_stack.dart';

class HeroSection extends StatelessComponent {
  const HeroSection({super.key});

  @override
  Component build(BuildContext context) {
    return section(classes: 'hero-section', [
      h1(classes: 'hero-headline', [
        .text('An open standard'),
        br(classes: 'hero-br-mobile'),
        .text(' for'),
        br(classes: 'hero-br-desktop'),
        .text(' golden test'),
        br(classes: 'hero-br-mobile'),
        .text(' screenshots.'),
      ]),
      p(classes: 'hero-subtitle', [
        .text(
          'Multi-image scenes, renderer data, and custom bounds—embedded inside standard PNGs.',
        ),
      ]),
      div(classes: 'hero-cta-row', [
        a(
          href: '/get-started',
          classes: 'btn-primary',
          [.text('Get Started')],
        ),
        a(
          href: 'https://github.com/sponsors/matthew-carroll',
          target: Target.blank,
          attributes: {'rel': 'noopener noreferrer'},
          classes: 'btn-secondary',
          [
            span(classes: 'heart-icon', [.text('♡')]),
            .text('Sponsor on GitHub'),
          ],
        ),
      ]),
      const HeroGlassStack(),
    ]);
  }
}
