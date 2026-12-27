import 'dart:async';

import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';
import 'package:universal_web/js_interop.dart';
import 'package:universal_web/web.dart' as web;

import 'syntax_highlighter.dart';

@client
class GetStartedInteractive extends StatefulComponent {
  const GetStartedInteractive({super.key});

  @override
  State<GetStartedInteractive> createState() => _GetStartedInteractiveState();
}

class _GetStartedInteractiveState extends State<GetStartedInteractive> {
  String _selectedId = 'dart';
  String? _copiedKey;
  Timer? _copyResetTimer;
  JSFunction? _hashListener;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) return;

    _syncFromHash();
    _hashListener = ((web.Event _) => _syncFromHash()).toJS;
    web.window.addEventListener('hashchange', _hashListener);
  }

  void _syncFromHash() {
    final raw = web.window.location.hash.replaceFirst('#', '').trim().toLowerCase();
    if (raw.isEmpty) return;
    final match = _guides.where((g) => g.id == raw).firstOrNull;
    if (match != null && match.id != _selectedId) {
      setState(() {
        _selectedId = match.id;
      });
    }
  }

  void _selectGuide(String id) {
    if (_selectedId == id) return;
    setState(() {
      _selectedId = id;
      _copiedKey = null;
    });
    if (kIsWeb) {
      final pathname = web.window.location.pathname;
      final search = web.window.location.search;
      web.window.history.replaceState(null, '', '$pathname$search#$id');
    }
  }

  void _copySnippet(String key, String code) {
    if (!kIsWeb) return;
    web.window.navigator.clipboard.writeText(code);
    _copyResetTimer?.cancel();
    setState(() {
      _copiedKey = key;
    });
    _copyResetTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) {
        setState(() {
          _copiedKey = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _copyResetTimer?.cancel();
    if (kIsWeb && _hashListener != null) {
      web.window.removeEventListener('hashchange', _hashListener);
    }
    super.dispose();
  }

  @override
  Component build(BuildContext context) {
    final guide = _guides.firstWhere(
      (g) => g.id == _selectedId,
      orElse: () => _guides.first,
    );

    return div(classes: 'quickstart-shell', [
      // Platform / Language Picker Tabs
      div(
        classes: 'platform-tabs',
        attributes: {'role': 'tablist', 'aria-label': 'Choose your platform'},
        [
          for (final item in _guides)
            button(
              type: ButtonType.button,
              classes: 'platform-tab${item.id == guide.id ? ' platform-tab-active' : ''}',
              attributes: {
                'role': 'tab',
                'aria-selected': item.id == guide.id ? 'true' : 'false',
              },
              events: {'click': (_) => _selectGuide(item.id)},
              [
                img(
                  src: item.logoPath,
                  alt: '${item.name} logo',
                  classes: 'platform-tab-logo',
                ),
                span(classes: 'platform-tab-name', [.text(item.name)]),
              ],
            ),
        ],
      ),

      // Single-line ecosystem distribution link
      p(classes: 'quickstart-registry-line', [
        .text('View on '),
        a(
          href: guide.registryUrl,
          target: Target.blank,
          attributes: {'rel': 'noopener noreferrer'},
          classes: 'quickstart-registry-link',
          [.text(guide.registryName)],
        ),
      ]),

      // Step-by-step Quickstart Cards
      div(classes: 'quickstart-steps', [
        _buildStep(
          stepNumber: '1',
          title: guide.installTitle,
          description: guide.installNote,
          fileLabel: guide.installFileLabel,
          snippetKey: '${guide.id}-install',
          snippet: guide.installCode,
          language: guide.installLanguage,
        ),
        _buildStep(
          stepNumber: '2',
          title: 'Write a multi-image golden scene',
          description: 'Embed structured scene, renderer, and bounding-box metadata directly into a PNG without decoding or re-encoding IDAT pixel data.',
          fileLabel: guide.codeFileLabel,
          snippetKey: '${guide.id}-write',
          snippet: guide.writeCode,
          language: guide.codeLanguage,
        ),
        _buildStep(
          stepNumber: '3',
          title: 'Read, validate, or strip metadata',
          description: 'Inspect golden scenes in test runners, CI diagnostics, or review tools. Plain PNGs without an "opengolden" chunk return null/empty cleanly.',
          fileLabel: guide.codeFileLabel,
          snippetKey: '${guide.id}-read',
          snippet: guide.readCode,
          language: guide.codeLanguage,
        ),
      ]),
    ]);
  }

  Component _buildStep({
    required String stepNumber,
    required String title,
    required String description,
    required String fileLabel,
    required String snippetKey,
    required String snippet,
    required SyntaxLanguage language,
  }) {
    final isCopied = _copiedKey == snippetKey;
    return div(classes: 'quickstart-step', [
      div(classes: 'step-header', [
        span(classes: 'step-badge', [.text(stepNumber)]),
        div(classes: 'step-heading-group', [
          h2(classes: 'step-title', [.text(title)]),
          p(classes: 'step-description', [.text(description)]),
        ]),
      ]),
      div(classes: 'code-panel', [
        div(classes: 'code-panel-bar', [
          span(classes: 'code-file-label', [.text(fileLabel)]),
          button(
            type: ButtonType.button,
            classes: 'code-copy-btn${isCopied ? ' code-copy-btn-copied' : ''}',
            events: {'click': (_) => _copySnippet(snippetKey, snippet)},
            [.text(isCopied ? 'Copied' : 'Copy')],
          ),
        ]),
        pre(classes: 'code-pre', [
          code(
            classes: 'code-block language-${language.name}',
            SyntaxHighlighter.highlight(snippet, language),
          ),
        ]),
      ]),
    ]);
  }
}

class _PlatformGuide {
  const _PlatformGuide({
    required this.id,
    required this.name,
    required this.logoPath,
    required this.registryName,
    required this.registryUrl,
    required this.installTitle,
    required this.installNote,
    required this.installFileLabel,
    required this.installLanguage,
    required this.installCode,
    required this.codeFileLabel,
    required this.codeLanguage,
    required this.writeCode,
    required this.readCode,
  });

  final String id;
  final String name;
  final String logoPath;
  final String registryName;
  final String registryUrl;
  final String installTitle;
  final String installNote;
  final String installFileLabel;
  final SyntaxLanguage installLanguage;
  final String installCode;
  final String codeFileLabel;
  final SyntaxLanguage codeLanguage;
  final String writeCode;
  final String readCode;
}

const _guides = <_PlatformGuide>[
  _PlatformGuide(
    id: 'dart',
    name: 'Dart / Flutter',
    logoPath: '/images/ecosystems/dart.svg',
    registryName: 'pub.dev',
    registryUrl: 'https://pub.dev/packages/open_golden',
    installTitle: 'Add open_golden to your pubspec',
    installNote: 'Works in both Flutter widget test suites and standalone Dart projects.',
    installFileLabel: 'Terminal',
    installLanguage: SyntaxLanguage.bash,
    installCode: '''flutter pub add --dev open_golden
# or for pure Dart packages:
dart pub add --dev open_golden''',
    codeFileLabel: 'golden_scene_example.dart',
    codeLanguage: SyntaxLanguage.dart,
    writeCode: '''import 'dart:io';
import 'package:open_golden/open_golden.dart';

void main() {
  final pngBytes = File('login_scene.png').readAsBytesSync();

  const document = OpenGoldenDocument(
    sceneType: SceneType.golden,
    name: 'Login Screen States',
    environment: Environment(
      hostOs: 'macos',
      devicePixelRatio: 3.0,
    ),
    goldens: [
      ImageEntry(
        id: 'ios_light_default',
        bounds: PixelRect(x: 48, y: 104, width: 340, height: 484),
        environment: Environment(
          simulatedPlatform: 'ios',
          colorScheme: 'light',
        ),
      ),
      ImageEntry(
        id: 'ios_dark_default',
        bounds: PixelRect(x: 430, y: 104, width: 340, height: 484),
        environment: Environment(
          simulatedPlatform: 'ios',
          colorScheme: 'dark',
        ),
      ),
    ],
  );

  // Embed metadata losslessly without touching IDAT pixel bytes.
  final updatedPng = OpenGolden.write(pngBytes, document);
  File('login_scene.png').writeAsBytesSync(updatedPng);
}''',
    readCode: '''final bytes = File('login_scene.png').readAsBytesSync();

// Read and validate metadata (returns null for plain PNGs).
final scene = OpenGolden.read(bytes);
print(scene?.name); // Login Screen States
print(scene?.goldens?.length); // 2

// Strip metadata while preserving all other PNG chunks byte-for-byte.
final strippedPng = OpenGolden.strip(bytes);
print(OpenGolden.hasMetadata(strippedPng)); // false''',
  ),
  _PlatformGuide(
    id: 'swift',
    name: 'Swift',
    logoPath: '/images/ecosystems/swift.svg',
    registryName: 'GitHub',
    registryUrl: 'https://github.com/matthew-carroll/open_golden/releases',
    installTitle: 'Add OpenGolden via Swift Package Manager',
    installNote: 'Compiles cleanly on macOS, iOS/Apple platforms, and Linux.',
    installFileLabel: 'Package.swift',
    installLanguage: SyntaxLanguage.swift,
    installCode: '''dependencies: [
    .package(url: "https://github.com/matthew-carroll/open_golden.git", from: "0.1.0"),
],
targets: [
    .testTarget(
        name: "MyAppTests",
        dependencies: [
            .product(name: "OpenGolden", package: "open_golden"),
        ]
    ),
]''',
    codeFileLabel: 'GoldenSceneExample.swift',
    codeLanguage: SyntaxLanguage.swift,
    writeCode: '''import Foundation
import OpenGolden

let pngURL = URL(fileURLWithPath: "login_scene.png")
let pngData = try Data(contentsOf: pngURL)

let document = OpenGoldenDocument(
    sceneType: .golden,
    name: "Login Screen States",
    environment: Environment(
        hostOs: "macos",
        devicePixelRatio: 3.0
    ),
    goldens: [
        ImageEntry(
            id: "ios_light_default",
            bounds: PixelRect(x: 48, y: 104, width: 340, height: 484),
            environment: Environment(simulatedPlatform: "ios", colorScheme: "light")
        ),
        ImageEntry(
            id: "ios_dark_default",
            bounds: PixelRect(x: 430, y: 104, width: 340, height: 484),
            environment: Environment(simulatedPlatform: "ios", colorScheme: "dark")
        ),
    ]
)

// Embed metadata losslessly (replaces any existing "opengolden" chunk).
let updatedPNG = try OpenGolden.write(pngData, document: document)
try updatedPNG.write(to: pngURL)''',
    readCode: '''// Read and validate metadata (returns nil for plain PNGs).
let scene = try OpenGolden.read(contentsOf: pngURL)
print(scene?.name ?? "") // Login Screen States
print(scene?.goldens?.count ?? 0) // 2

// Strip metadata while preserving all other PNG chunks byte-for-byte.
let strippedPNG = try OpenGolden.strip(updatedPNG)
print(try OpenGolden.hasMetadata(strippedPNG)) // false''',
  ),
  _PlatformGuide(
    id: 'kotlin',
    name: 'Kotlin',
    logoPath: '/images/ecosystems/kotlin.svg',
    registryName: 'Maven Central',
    registryUrl: 'https://central.sonatype.com/artifact/org.opengolden/open-golden',
    installTitle: 'Add open-golden to Gradle',
    installNote: 'Includes Java-friendly @JvmStatic and @JvmOverloads entry points.',
    installFileLabel: 'build.gradle.kts',
    installLanguage: SyntaxLanguage.kotlin,
    installCode: '''dependencies {
    testImplementation("org.opengolden:open-golden:0.1.0")
}''',
    codeFileLabel: 'GoldenSceneExample.kt',
    codeLanguage: SyntaxLanguage.kotlin,
    writeCode: '''import java.nio.file.Files
import java.nio.file.Path
import org.opengolden.*

fun main() {
    val path = Path.of("login_scene.png")
    val pngBytes = Files.readAllBytes(path)

    val document = OpenGoldenDocument(
        sceneType = SceneType.GOLDEN,
        name = "Login Screen States",
        environment = Environment(
            hostOs = "macos",
            devicePixelRatio = 3.0,
        ),
        goldens = listOf(
            ImageEntry(
                id = "android_light_default",
                bounds = PixelRect(x = 48, y = 104, width: 340, height: 484),
                environment = Environment(simulatedPlatform = "android", colorScheme = "light"),
            ),
            ImageEntry(
                id = "android_dark_default",
                bounds = PixelRect(x = 430, y = 104, width: 340, height: 484),
                environment = Environment(simulatedPlatform = "android", colorScheme = "dark"),
            ),
        ),
    )

    val updatedPng = OpenGolden.write(pngBytes, document)
    Files.write(path, updatedPng)
}''',
    readCode: '''val bytes = Files.readAllBytes(Path.of("login_scene.png"))

// Read and validate metadata (returns null for plain PNGs).
val scene = OpenGolden.read(bytes)
println(scene?.name) // Login Screen States
println(scene?.goldens?.size) // 2

// Strip metadata while preserving all other PNG chunks byte-for-byte.
val strippedPng = OpenGolden.strip(bytes)
println(OpenGolden.hasMetadata(strippedPng)) // false''',
  ),
  _PlatformGuide(
    id: 'typescript',
    name: 'TypeScript',
    logoPath: '/images/ecosystems/typescript.svg',
    registryName: 'npm',
    registryUrl: 'https://www.npmjs.com/package/open-golden',
    installTitle: 'Install open-golden from npm',
    installNote: 'Uses standard ECMAScript & Node.js built-ins with full TypeScript types.',
    installFileLabel: 'Terminal',
    installLanguage: SyntaxLanguage.bash,
    installCode: '''npm install --save-dev open-golden
# or with pnpm / yarn:
pnpm add -D open-golden''',
    codeFileLabel: 'goldenSceneExample.ts',
    codeLanguage: SyntaxLanguage.typescript,
    writeCode: '''import { readFileSync, writeFileSync } from "node:fs";
import { write, type OpenGoldenDocument } from "open-golden";

const pngBytes = readFileSync("login_scene.png");

const document: OpenGoldenDocument = {
  schemaVersion: "0.1.0",
  sceneType: "golden",
  name: "Login Screen States",
  environment: {
    hostOs: "macos",
    devicePixelRatio: 3.0,
  },
  goldens: [
    {
      id: "ios_light_default",
      bounds: { x: 48, y: 104, width: 340, height: 484 },
      environment: { simulatedPlatform: "ios", colorScheme: "light" },
    },
    {
      id: "ios_dark_default",
      bounds: { x: 430, y: 104, width: 340, height: 484 },
      environment: { simulatedPlatform: "ios", colorScheme: "dark" },
    },
  ],
};

const updatedPng = write(pngBytes, document);
writeFileSync("login_scene.png", updatedPng);''',
    readCode: '''import { readFileSync } from "node:fs";
import { read, strip, hasMetadata, effectiveEnvironmentFor } from "open-golden";

const bytes = readFileSync("login_scene.png");

// Read and validate metadata (returns null for plain PNGs).
const scene = read(bytes);
console.log(scene?.name); // Login Screen States

if (scene?.goldens?.[0]) {
  console.log(effectiveEnvironmentFor(scene, scene.goldens[0]));
}

const strippedPng = strip(bytes);
console.log(hasMetadata(strippedPng)); // false''',
  ),
  _PlatformGuide(
    id: 'python',
    name: 'Python',
    logoPath: '/images/ecosystems/python.svg',
    registryName: 'PyPI',
    registryUrl: 'https://pypi.org/project/open-golden/',
    installTitle: 'Install open-golden from PyPI',
    installNote: 'Uses only the Python standard library—no Pillow or C extensions needed.',
    installFileLabel: 'Terminal',
    installLanguage: SyntaxLanguage.bash,
    installCode: '''pip install open-golden
# or with uv:
uv add --dev open-golden''',
    codeFileLabel: 'golden_scene_example.py',
    codeLanguage: SyntaxLanguage.python,
    writeCode: '''from pathlib import Path
import open_golden
from open_golden import (
    Environment,
    ImageEntry,
    OpenGoldenDocument,
    PixelRect,
    SceneType,
)

png_path = Path("login_scene.png")
png_bytes = png_path.read_bytes()

document = OpenGoldenDocument(
    scene_type=SceneType.GOLDEN,
    name="Login Screen States",
    environment=Environment(
        host_os="macos",
        device_pixel_ratio=3.0,
    ),
    goldens=[
        ImageEntry(
            id="ios_light_default",
            bounds=PixelRect(x=48, y=104, width=340, height=484),
            environment=Environment(simulated_platform="ios", color_scheme="light"),
        ),
        ImageEntry(
            id="ios_dark_default",
            bounds=PixelRect(x=430, y=104, width=340, height=484),
            environment=Environment(simulated_platform="ios", color_scheme="dark"),
        ),
    ],
)

updated_png = open_golden.write(png_bytes, document)
png_path.write_bytes(updated_png)''',
    readCode: '''import open_golden

# Read and validate metadata directly from bytes or a file path.
scene = open_golden.read_file("login_scene.png")
assert scene is not None
print(scene.name)  # Login Screen States
print(len(scene.goldens or []))  # 2

stripped_png = open_golden.strip(png_path.read_bytes())
print(open_golden.has_metadata(stripped_png))  # False''',
  ),
  _PlatformGuide(
    id: 'rust',
    name: 'Rust',
    logoPath: '/images/ecosystems/rust.svg',
    registryName: 'crates.io',
    registryUrl: 'https://crates.io/crates/open-golden',
    installTitle: 'Add open-golden with Cargo',
    installNote: 'Requires Rust 1.75+. Self-contained CRC-32, RFC 1950 zlib, and JSON codecs.',
    installFileLabel: 'Terminal',
    installLanguage: SyntaxLanguage.bash,
    installCode: '''cargo add --dev open-golden''',
    codeFileLabel: 'golden_scene_example.rs',
    codeLanguage: SyntaxLanguage.rust,
    writeCode: '''use open_golden::{
    Environment, ImageEntry, OpenGoldenDocument, OpenGoldenError, PixelRect, SceneType,
};

fn write_scene(png_bytes: &[u8]) -> Result<Vec<u8>, OpenGoldenError> {
    let mut doc = OpenGoldenDocument::new(SceneType::Golden);
    doc.name = Some("Login Screen States".to_string());
    doc.environment = Some(Environment {
        host_os: Some("macos".to_string()),
        device_pixel_ratio: Some(3.0),
        ..Default::default()
    });
    doc.goldens = Some(vec![
        ImageEntry {
            id: Some("ios_light_default".to_string()),
            bounds: Some(PixelRect::new(48, 104, 340, 484)),
            ..Default::default()
        },
        ImageEntry {
            id: Some("ios_dark_default".to_string()),
            bounds: Some(PixelRect::new(430, 104, 340, 484)),
            ..Default::default()
        },
    ]);

    // Embed metadata losslessly (compress = false).
    open_golden::write(png_bytes, &doc, false)
}''',
    readCode: '''fn inspect_scene(png_bytes: &[u8]) -> Result<(), open_golden::OpenGoldenError> {
    // Returns Ok(None) for plain PNGs without an "opengolden" chunk.
    if let Some(scene) = open_golden::read(png_bytes)? {
        println!("Scene: {:?}", scene.name);
    }

    let stripped = open_golden::strip(png_bytes)?;
    assert!(!open_golden::has_metadata(&stripped)?);
    Ok(())
}''',
  ),
  _PlatformGuide(
    id: 'dotnet',
    name: '.NET / C#',
    logoPath: '/images/ecosystems/dotnet.svg',
    registryName: 'NuGet',
    registryUrl: 'https://www.nuget.org/packages/OpenGolden',
    installTitle: 'Add OpenGolden from NuGet',
    installNote: 'Zero third-party dependencies—uses System.Text.Json and System.IO.Compression.',
    installFileLabel: 'Terminal',
    installLanguage: SyntaxLanguage.bash,
    installCode: '''dotnet add package OpenGolden''',
    codeFileLabel: 'GoldenSceneExample.cs',
    codeLanguage: SyntaxLanguage.csharp,
    writeCode: '''using OpenGolden;
using OpenGoldenApi = OpenGolden.OpenGolden;

byte[] pngBytes = File.ReadAllBytes("login_scene.png");

var document = new OpenGoldenDocument
{
    SceneType = SceneType.Golden,
    Name = "Login Screen States",
    Environment = new OpenGoldenEnvironment
    {
        HostOs = "macos",
        DevicePixelRatio = 3.0,
    },
    Goldens =
    [
        new ImageEntry
        {
            Id = "ios_light_default",
            Bounds = new PixelRect(48, 104, 340, 484),
            Environment = new OpenGoldenEnvironment
            {
                SimulatedPlatform = "ios",
                ColorScheme = "light",
            },
        },
        new ImageEntry
        {
            Id = "ios_dark_default",
            Bounds = new PixelRect(430, 104, 340, 484),
            Environment = new OpenGoldenEnvironment
            {
                SimulatedPlatform = "ios",
                ColorScheme = "dark",
            },
        },
    ],
};

byte[] updatedPng = OpenGoldenApi.Write(pngBytes, document);
File.WriteAllBytes("login_scene.png", updatedPng);''',
    readCode: '''byte[] bytes = File.ReadAllBytes("login_scene.png");

// Read and validate metadata (returns null for plain PNGs).
OpenGoldenDocument? scene = OpenGoldenApi.Read(bytes);
Console.WriteLine(scene?.Name); // Login Screen States

byte[] strippedPng = OpenGoldenApi.Strip(bytes);
Console.WriteLine(OpenGoldenApi.HasMetadata(strippedPng)); // False''',
  ),
];
