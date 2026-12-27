import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../components/docs_interactive.dart';

class DocsPage extends StatelessComponent {
  const DocsPage({super.key});

  @override
  Component build(BuildContext context) {
    return main_(classes: 'docs-main', [
      section(classes: 'docs-section', [
        const DocsInteractive(),
      ]),
    ]);
  }
}
