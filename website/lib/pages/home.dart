import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../components/combine_scene_section.dart';
import '../components/ecosystems_section.dart';
import '../components/hero_section.dart';
import '../components/invisible_elements_section.dart';
import '../components/page_meta.dart';
import '../components/track_renderers_section.dart';

class Home extends StatelessComponent {
  const Home({super.key});

  @override
  Component build(BuildContext context) {
    return Component.fragment([
      const PageMeta(
        path: '/',
        title: 'OpenGolden — An open standard for golden test screenshots',
        description: 'Multi-image scenes, renderer data, and custom bounds—embedded inside standard PNGs.',
        imagePath: '/images/og/home.jpg',
        imageAlt: 'OpenGolden — An open standard for golden test screenshots. Multi-image scenes, renderer data, and custom bounds embedded inside standard PNGs.',
      ),
      main_([
        const HeroSection(),
        const CombineSceneSection(),
        const TrackRenderersSection(),
        const InvisibleElementsSection(),
        const EcosystemsSection(),
      ]),
    ]);
  }
}
