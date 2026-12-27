// dart format off
// ignore_for_file: type=lint

// GENERATED FILE, DO NOT MODIFY
// Generated with jaspr_builder

import 'package:jaspr/client.dart';

import 'package:website/components/docs_interactive.dart'
    deferred as _docs_interactive;
import 'package:website/components/get_started_interactive.dart'
    deferred as _get_started_interactive;
import 'package:website/components/header.dart' deferred as _header;
import 'package:website/components/hero_glass_stack.dart'
    deferred as _hero_glass_stack;

/// Default [ClientOptions] for use with your Jaspr project.
///
/// Use this to initialize Jaspr **before** calling [runApp].
///
/// Example:
/// ```dart
/// import 'main.client.options.dart';
///
/// void main() {
///   Jaspr.initializeApp(
///     options: defaultClientOptions,
///   );
///
///   runApp(...);
/// }
/// ```
ClientOptions get defaultClientOptions => ClientOptions(clients: _$clients);

// A top-level function, so hot reload picks up added or removed clients.
Map<String, ClientLoader> _$clients() => {
  'docs_interactive': ClientLoader(
    (p) => _docs_interactive.DocsInteractive(),
    loader: _docs_interactive.loadLibrary,
    libraryId: kDebugMode
        ? 'package:website/components/docs_interactive.dart'
        : null,
  ),
  'get_started_interactive': ClientLoader(
    (p) => _get_started_interactive.GetStartedInteractive(),
    loader: _get_started_interactive.loadLibrary,
    libraryId: kDebugMode
        ? 'package:website/components/get_started_interactive.dart'
        : null,
  ),
  'header': ClientLoader(
    (p) => _header.Header(),
    loader: _header.loadLibrary,
    libraryId: kDebugMode ? 'package:website/components/header.dart' : null,
  ),
  'hero_glass_stack': ClientLoader(
    (p) => _hero_glass_stack.HeroGlassStack(),
    loader: _hero_glass_stack.loadLibrary,
    libraryId: kDebugMode
        ? 'package:website/components/hero_glass_stack.dart'
        : null,
  ),
};
