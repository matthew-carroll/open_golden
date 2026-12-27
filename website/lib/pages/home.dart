import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../components/combine_scene_section.dart';
import '../components/ecosystems_section.dart';
import '../components/hero_section.dart';
import '../components/invisible_elements_section.dart';
import '../components/track_renderers_section.dart';

class Home extends StatelessComponent {
  const Home({super.key});

  @override
  Component build(BuildContext context) {
    return main_([
      const HeroSection(),
      const CombineSceneSection(),
      const TrackRenderersSection(),
      const InvisibleElementsSection(),
      const EcosystemsSection(),
    ]);
  }
}
