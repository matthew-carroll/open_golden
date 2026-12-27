// dart format off
// ignore_for_file: type=lint

// GENERATED FILE, DO NOT MODIFY
// Generated with jaspr_builder

import 'package:jaspr/server.dart';
import 'package:website/components/docs_interactive.dart' as _docs_interactive;
import 'package:website/components/get_started_interactive.dart'
    as _get_started_interactive;
import 'package:website/components/header.dart' as _header;
import 'package:website/components/hero_glass_stack.dart' as _hero_glass_stack;

/// Default [ServerOptions] for use with your Jaspr project.
///
/// Use this to initialize Jaspr **before** calling [runApp].
///
/// Example:
/// ```dart
/// import 'main.server.options.dart';
///
/// void main() {
///   Jaspr.initializeApp(
///     options: defaultServerOptions,
///   );
///
///   runApp(...);
/// }
/// ```
ServerOptions get defaultServerOptions => ServerOptions(
  clientId: 'main.client.dart.js',
  clients: {
    _docs_interactive.DocsInteractive:
        ClientTarget<_docs_interactive.DocsInteractive>('docs_interactive'),
    _get_started_interactive.GetStartedInteractive:
        ClientTarget<_get_started_interactive.GetStartedInteractive>(
          'get_started_interactive',
        ),
    _header.Header: ClientTarget<_header.Header>('header'),
    _hero_glass_stack.HeroGlassStack:
        ClientTarget<_hero_glass_stack.HeroGlassStack>('hero_glass_stack'),
  },
);
