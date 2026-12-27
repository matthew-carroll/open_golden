import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import 'glass_scene_pane.dart';

class InvisibleElementsSection extends StatelessComponent {
  const InvisibleElementsSection({super.key});

  @override
  Component build(BuildContext context) {
    return section(id: 'invisible-elements', classes: 'invisible-section', [
      div(classes: 'invisible-copy', [
        h2(classes: 'section-title', [.text('Track Invisible Elements')]),
        p(classes: 'section-subtitle', [
          .text(
            'Add custom bounds and data so that your golden tests can track invisible elements, like semantic labels and focus.',
          ),
        ]),
      ]),
      // Compact 2-pane tilted glass stack: bottom screenshots, top glowing energy bounds
      div(classes: 'multipane-stage invisible-stack-stage', [
        div(classes: 'multipane-stack', [
          const GlassSlab3D(
            classes: 'invisible-slab-bottom',
            child: GoldenScreenshotsGrid(),
          ),
          const GlassSlab3D(
            classes: 'invisible-slab-top',
            child: ElementBoundsOverlaySvg(
              filterId: 'invisible-energy-bounds',
              energyMode: true,
            ),
          ),
        ]),
      ]),
    ]);
  }
}
