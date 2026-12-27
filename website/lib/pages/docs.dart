import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../components/docs_interactive.dart';
import '../components/page_meta.dart';

class DocsPage extends StatelessComponent {
  const DocsPage({super.key});

  @override
  Component build(BuildContext context) {
    return Component.fragment([
      const PageMeta(
        path: '/docs',
        title: 'Docs — OpenGolden',
        description: 'Jump into OpenGolden coding with examples for common tasks.',
        imagePath: '/images/og/docs.jpg',
        imageAlt: 'OpenGolden Documentation — Jump into OpenGolden coding with examples for common tasks.',
      ),
      main_(classes: 'docs-main', [
        section(classes: 'docs-section', [
          const DocsInteractive(),
        ]),
      ]),
    ]);
  }
}
