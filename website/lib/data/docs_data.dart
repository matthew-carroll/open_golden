import '../components/syntax_highlighter.dart';

const openGoldenApiVersion = '0.1.0';

class DocsLanguage {
  const DocsLanguage({
    required this.id,
    required this.name,
    required this.shortName,
    required this.logoPath,
    required this.syntax,
    required this.fileExt,
  });

  final String id;
  final String name;
  final String shortName;
  final String logoPath;
  final SyntaxLanguage syntax;
  final String fileExt;
}

class DocsGoalGroup {
  const DocsGoalGroup({
    this.title,
    required this.goals,
  });

  final String? title;
  final List<DocsGoal> goals;
}

class DocsPlatformTool {
  const DocsPlatformTool({
    required this.platform,
    required this.logoPath,
    required this.toolName,
    required this.url,
  });

  final String platform;
  final String logoPath;
  final String toolName;
  final String url;
}

class DocsGoal {
  const DocsGoal({
    required this.id,
    required this.menuLabel,
    required this.title,
    required this.summary,
    this.paragraphs = const [],
    this.platformTools = const [],
    this.closingParagraphs = const [],
    this.fileStem = '',
    this.notes = const [],
    this.snippets = const {},
  });

  final String id;
  final String menuLabel;
  final String title;
  final String summary;
  final List<String> paragraphs;
  final List<DocsPlatformTool> platformTools;
  final List<String> closingParagraphs;
  final String fileStem;
  final List<String> notes;
  final Map<String, String> snippets;
}

const docsLanguages = <DocsLanguage>[
  DocsLanguage(
    id: 'dart',
    name: 'Dart / Flutter',
    shortName: 'Dart',
    logoPath: '/images/ecosystems/dart.svg',
    syntax: SyntaxLanguage.dart,
    fileExt: 'dart',
  ),
  DocsLanguage(
    id: 'swift',
    name: 'Swift / iOS & Mac',
    shortName: 'Swift',
    logoPath: '/images/ecosystems/swift.svg',
    syntax: SyntaxLanguage.swift,
    fileExt: 'swift',
  ),
  DocsLanguage(
    id: 'kotlin',
    name: 'Kotlin / Android',
    shortName: 'Kotlin',
    logoPath: '/images/ecosystems/kotlin.svg',
    syntax: SyntaxLanguage.kotlin,
    fileExt: 'kt',
  ),
  DocsLanguage(
    id: 'dotnet',
    name: 'C# / .NET',
    shortName: 'C# / .NET',
    logoPath: '/images/ecosystems/dotnet.svg',
    syntax: SyntaxLanguage.csharp,
    fileExt: 'cs',
  ),
  DocsLanguage(
    id: 'rust',
    name: 'Rust',
    shortName: 'Rust',
    logoPath: '/images/ecosystems/rust.svg',
    syntax: SyntaxLanguage.rust,
    fileExt: 'rs',
  ),
  DocsLanguage(
    id: 'typescript',
    name: 'TypeScript',
    shortName: 'TypeScript',
    logoPath: '/images/ecosystems/typescript.svg',
    syntax: SyntaxLanguage.typescript,
    fileExt: 'ts',
  ),
  DocsLanguage(
    id: 'python',
    name: 'Python',
    shortName: 'Python',
    logoPath: '/images/ecosystems/python.svg',
    syntax: SyntaxLanguage.python,
    fileExt: 'py',
  ),
];

const docsGoalGroups = <DocsGoalGroup>[
  DocsGoalGroup(
    goals: [
      DocsGoal(
        id: 'introduction',
        menuLabel: 'Introduction',
        title: 'Introduction',
        summary: 'OpenGolden stores golden scene metadata inside standard PNG files, without generating, reading, or writing any pixels.',
        paragraphs: [
          'Use your platform’s standard screenshotting and image tools to create a golden scene PNG, then use OpenGolden to store the layout, bounds, environment, and structure of that scene directly inside the file.',
        ],
        platformTools: [
          DocsPlatformTool(
            platform: 'Flutter',
            logoPath: '/images/ecosystems/dart.svg',
            toolName: 'flutter_test_goldens',
            url: 'https://fluttergoldens.com',
          ),
          DocsPlatformTool(
            platform: 'Swift',
            logoPath: '/images/ecosystems/swift.svg',
            toolName: 'swift-snapshot-testing',
            url: 'https://github.com/pointfreeco/swift-snapshot-testing',
          ),
          DocsPlatformTool(
            platform: 'Kotlin',
            logoPath: '/images/ecosystems/kotlin.svg',
            toolName: 'Paparazzi',
            url: 'https://github.com/cashapp/paparazzi',
          ),
          DocsPlatformTool(
            platform: 'TypeScript',
            logoPath: '/images/ecosystems/typescript.svg',
            toolName: 'Playwright',
            url: 'https://playwright.dev/docs/test-snapshots',
          ),
          DocsPlatformTool(
            platform: 'Python',
            logoPath: '/images/ecosystems/python.svg',
            toolName: 'pytest-image-snapshot',
            url: 'https://pypi.org/project/pytest-image-snapshot/',
          ),
          DocsPlatformTool(
            platform: 'Rust',
            logoPath: '/images/ecosystems/rust.svg',
            toolName: 'egui_kittest',
            url: 'https://docs.rs/egui_kittest',
          ),
          DocsPlatformTool(
            platform: '.NET / C#',
            logoPath: '/images/ecosystems/dotnet.svg',
            toolName: 'Verify',
            url: 'https://github.com/VerifyTests/Verify',
          ),
        ],
        closingParagraphs: [
          'When reading through the guides on how to code common OpenGolden tasks, select your desired language in the dropdown at the top of the Docs menu to switch all code examples.',
        ],
      ),
      DocsGoal(
        id: 'read-file',
        menuLabel: 'Read a file',
        title: 'Read an OpenGolden file',
        summary: 'Load a PNG file from disk, check whether it contains an "opengolden" chunk, and inspect its scene type, environment, and screenshot entries.',
        fileStem: 'read_file',
        notes: [
          'Valid plain PNG files without an "opengolden" chunk return null / nil / None instead of throwing an error.',
          'Chunk CRC-32 checksums, UTF-8 encoding, schema version compatibility, and bounds are verified automatically on read.',
          'Readers transparently handle both uncompressed and zlib-compressed metadata chunks.',
        ],
        snippets: {
          'dart': '''import 'dart:io';
import 'package:open_golden/open_golden.dart';

Future<void> main() async {
  final file = File('login_scene.png');
  final doc = await OpenGolden.readFile(file);

  if (doc == null) {
    print('Plain PNG — no OpenGolden metadata.');
    return;
  }

  print('Scene: \${doc.name ?? 'Untitled'} (\${doc.sceneType.value})');
  for (final entry in doc.goldens ?? const []) {
    final b = entry.bounds;
    print('- \${entry.id}: \${b?.width}x\${b?.height} at (\${b?.x}, \${b?.y})');
  }
}''',
          'swift': '''import Foundation
import OpenGolden

let url = URL(fileURLWithPath: "login_scene.png")
guard let doc = try OpenGolden.read(contentsOf: url) else {
    print("Plain PNG — no OpenGolden metadata.")
    exit(0)
}

print("Scene: \\(doc.name ?? "Untitled") (\\(doc.sceneType.rawValue))")
for entry in doc.goldens ?? [] {
    if let b = entry.bounds {
        print("- \\(entry.id ?? "unnamed"): \\(b.width)x\\(b.height) at (\\(b.x), \\(b.y))")
    }
}''',
          'kotlin': '''import java.nio.file.Path
import org.opengolden.OpenGolden

fun main() {
    val doc = OpenGolden.readFile(Path.of("login_scene.png"))
    if (doc == null) {
        println("Plain PNG — no OpenGolden metadata.")
        return
    }

    println("Scene: \${doc.name ?: "Untitled"} (\${doc.sceneType.value})")
    for (entry in doc.goldens.orEmpty()) {
        val b = entry.bounds
        println("- \${entry.id}: \${b?.width}x\${b?.height} at (\${b?.x}, \${b?.y})")
    }
}''',
          'typescript': '''import { readFile } from "open-golden";

const doc = await readFile("login_scene.png");
if (!doc) {
  console.log("Plain PNG — no OpenGolden metadata.");
} else {
  console.log(`Scene: \${doc.name ?? "Untitled"} (\${doc.sceneType})`);
  for (const entry of doc.goldens ?? []) {
    const b = entry.bounds;
    console.log(`- \${entry.id}: \${b?.width}x\${b?.height} at (\${b?.x}, \${b?.y})`);
  }
}''',
          'python': '''import open_golden

doc = open_golden.read_file("login_scene.png")
if doc is None:
    print("Plain PNG — no OpenGolden metadata.")
else:
    print(f"Scene: {doc.name or 'Untitled'} ({doc.scene_type.value})")
    for entry in doc.goldens or ():
        b = entry.bounds
        if b is not None:
            print(f"- {entry.id}: {b.width}x{b.height} at ({b.x}, {b.y})")''',
          'rust': '''use open_golden;

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let Some(doc) = open_golden::read_file("login_scene.png")? else {
        println!("Plain PNG — no OpenGolden metadata.");
        return Ok(());
    };

    println!(
        "Scene: {} ({})",
        doc.name.as_deref().unwrap_or("Untitled"),
        doc.scene_type,
    );
    for entry in doc.goldens.as_deref().unwrap_or(&[]) {
        if let Some(b) = entry.bounds {
            println!("- {:?}: {}x{} at ({}, {})", entry.id, b.width, b.height, b.x, b.y);
        }
    }
    Ok(())
}''',
          'dotnet': '''using System;
using OpenGoldenApi = OpenGolden.OpenGolden;

var doc = OpenGoldenApi.ReadFile("login_scene.png");
if (doc is null)
{
    Console.WriteLine("Plain PNG — no OpenGolden metadata.");
    return;
}

Console.WriteLine(\$"Scene: {doc.Name ?? "Untitled"} ({doc.SceneType})");
foreach (var entry in doc.Goldens ?? [])
{
    if (entry.Bounds is { } b)
    {
        Console.WriteLine(\$" - {entry.Id}: {b.Width}x{b.Height} at ({b.X}, {b.Y})");
    }
}''',
        },
      ),
      DocsGoal(
        id: 'write-file',
        menuLabel: 'Write a file',
        title: 'Write an OpenGolden file',
        summary: 'Embed an OpenGolden metadata document directly into an existing PNG file without decoding or re-encoding IDAT pixel data.',
        fileStem: 'write_file',
        notes: [
          'All non-"opengolden" PNG chunks (including IDAT pixels, color profiles, and other text chunks) are preserved byte-for-byte.',
          'Writing to a PNG that already has an "opengolden" chunk replaces the old chunk cleanly instead of creating duplicates.',
          'Pass compress: true (or the language equivalent) to opt into RFC 1950 zlib compression for large scenes.',
        ],
        snippets: {
          'dart': '''import 'dart:io';
import 'package:open_golden/open_golden.dart';

Future<void> main() async {
  const doc = OpenGoldenDocument(
    sceneType: SceneType.golden,
    name: 'Login Screen',
    environment: Environment(
      hostOs: 'macos',
      simulatedPlatform: 'ios',
      device: 'iPhone 16 Pro',
      devicePixelRatio: 3.0,
      colorScheme: 'light',
      locale: 'en-US',
    ),
  );

  // Writes uncompressed by default; pass `compress: true` for zlib.
  await OpenGolden.writeFile(File('login_scene.png'), doc);
}''',
          'swift': '''import Foundation
import OpenGolden

let doc = OpenGoldenDocument(
    sceneType: .golden,
    name: "Login Screen",
    environment: Environment(
        hostOs: "macos",
        simulatedPlatform: "ios",
        device: "iPhone 16 Pro",
        devicePixelRatio: 3.0,
        colorScheme: "light",
        locale: "en-US"
    )
)

// Writes uncompressed by default; pass `compress: true` for zlib.
try OpenGolden.write(doc, to: URL(fileURLWithPath: "login_scene.png"))''',
          'kotlin': '''import java.nio.file.Path
import org.opengolden.*

fun main() {
    val doc = OpenGoldenDocument(
        sceneType = SceneType.GOLDEN,
        name = "Login Screen",
        environment = Environment(
            hostOs = "macos",
            simulatedPlatform = "android",
            device = "Pixel 9",
            devicePixelRatio = 2.625,
            colorScheme = "light",
            locale = "en-US",
        ),
    )

    // Writes uncompressed by default; pass `compress = true` for zlib.
    OpenGolden.writeFile(Path.of("login_scene.png"), doc)
}''',
          'typescript': '''import { writeFile, type OpenGoldenDocument } from "open-golden";

const doc: OpenGoldenDocument = {
  schemaVersion: "0.1.0",
  sceneType: "golden",
  name: "Login Screen",
  environment: {
    hostOs: "linux",
    simulatedPlatform: "web",
    device: "Desktop 1440p",
    devicePixelRatio: 2,
    colorScheme: "light",
    locale: "en-US",
  },
};

// Writes uncompressed by default; pass `{ compress: true }` for zlib.
await writeFile("login_scene.png", doc);''',
          'python': '''import open_golden
from open_golden import Environment, OpenGoldenDocument, SceneType

doc = OpenGoldenDocument(
    scene_type=SceneType.GOLDEN,
    name="Login Screen",
    environment=Environment(
        host_os="linux",
        simulated_platform="web",
        device="Chromium Headless",
        device_pixel_ratio=2.0,
        color_scheme="light",
        locale="en-US",
    ),
)

# Writes uncompressed by default; pass `compress=True` for zlib.
open_golden.write_file("login_scene.png", doc)''',
          'rust': '''use open_golden::{Environment, OpenGoldenDocument, SceneType};

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mut doc = OpenGoldenDocument::new(SceneType::Golden);
    doc.name = Some("Login Screen".into());
    doc.environment = Some(Environment {
        host_os: Some("linux".into()),
        simulated_platform: Some("desktop".into()),
        device: Some("Ubuntu 24.04".into()),
        device_pixel_ratio: Some(2.0),
        color_scheme: Some("light".into()),
        locale: Some("en-US".into()),
        ..Default::default()
    });

    // Pass `true` as the third argument to enable zlib compression.
    open_golden::write_file("login_scene.png", &doc, false)?;
    Ok(())
}''',
          'dotnet': '''using OpenGolden;
using OpenGoldenApi = OpenGolden.OpenGolden;

var doc = new OpenGoldenDocument
{
    SceneType = SceneType.Golden,
    Name = "Login Screen",
    Environment = new OpenGoldenEnvironment
    {
        HostOs = "windows",
        SimulatedPlatform = "windows",
        Device = "Surface Laptop",
        DevicePixelRatio = 2.0,
        ColorScheme = "light",
        Locale = "en-US",
    },
};

// Writes uncompressed by default; pass `compress: true` for zlib.
OpenGoldenApi.WriteFile("login_scene.png", doc);''',
        },
      ),
      DocsGoal(
        id: 'add-goldens',
        menuLabel: 'Add golden screenshots',
        title: 'Add golden screenshots to a scene',
        summary: 'Register one or more golden screenshots in a scene by adding ImageEntry items with unique IDs, pixel bounds, and optional per-image environment overrides.',
        fileStem: 'add_goldens',
        notes: [
          'When a golden scene contains 2 or more entries, every entry must declare a unique id and physical pixel bounds.',
          'All bounds are validated against the PNG canvas dimensions (IHDR) when writing to the file.',
          'Omitted fields in an entry\'s environment automatically inherit from the document\'s root environment.',
        ],
        snippets: {
          'dart': '''import 'dart:io';
import 'package:open_golden/open_golden.dart';

Future<void> main() async {
  final file = File('login_scene.png');
  final existing = await OpenGolden.readFile(file);

  final updatedGoldens = [
    ...?existing?.goldens,
    const ImageEntry(
      id: 'login-empty',
      name: 'Empty form',
      bounds: PixelRect(x: 0, y: 0, width: 390, height: 844),
    ),
    const ImageEntry(
      id: 'login-dark',
      name: 'Dark mode',
      bounds: PixelRect(x: 414, y: 0, width: 390, height: 844),
      environment: Environment(colorScheme: 'dark'),
    ),
  ];

  final updated = OpenGoldenDocument(
    sceneType: SceneType.golden,
    name: existing?.name ?? 'Login States',
    environment: existing?.environment,
    goldens: updatedGoldens,
  );

  await OpenGolden.writeFile(file, updated);
}''',
          'swift': '''import Foundation
import OpenGolden

let url = URL(fileURLWithPath: "login_scene.png")
let existing = try OpenGolden.read(contentsOf: url)

let updatedGoldens = (existing?.goldens ?? []) + [
    ImageEntry(
        id: "login-empty",
        name: "Empty form",
        bounds: PixelRect(x: 0, y: 0, width: 390, height: 844)
    ),
    ImageEntry(
        id: "login-dark",
        name: "Dark mode",
        bounds: PixelRect(x: 414, y: 0, width: 390, height: 844),
        environment: Environment(colorScheme: "dark")
    ),
]

let updated = OpenGoldenDocument(
    sceneType: .golden,
    name: existing?.name ?? "Login States",
    environment: existing?.environment,
    goldens: updatedGoldens
)

try OpenGolden.write(updated, to: url)''',
          'kotlin': '''import java.nio.file.Path
import org.opengolden.*

fun main() {
    val path = Path.of("login_scene.png")
    val existing = OpenGolden.readFile(path)

    val updatedGoldens = existing?.goldens.orEmpty() + listOf(
        ImageEntry(
            id = "login-empty",
            name = "Empty form",
            bounds = PixelRect(x = 0, y = 0, width = 390, height = 844),
        ),
        ImageEntry(
            id = "login-dark",
            name = "Dark mode",
            bounds = PixelRect(x = 414, y = 0, width = 390, height = 844),
            environment = Environment(colorScheme = "dark"),
        ),
    )

    val updated = (existing ?: OpenGoldenDocument(sceneType = SceneType.GOLDEN, name = "Login States"))
        .copy(goldens = updatedGoldens)

    OpenGolden.writeFile(path, updated)
}''',
          'typescript': '''import { readFile, writeFile, type OpenGoldenDocument } from "open-golden";

const path = "login_scene.png";
const existing = await readFile(path);

const updated: OpenGoldenDocument = {
  ...(existing ?? {
    schemaVersion: "0.1.0",
    sceneType: "golden",
    name: "Login States",
  }),
  goldens: [
    ...(existing?.goldens ?? []),
    {
      id: "login-empty",
      name: "Empty form",
      bounds: { x: 0, y: 0, width: 390, height: 844 },
    },
    {
      id: "login-dark",
      name: "Dark mode",
      bounds: { x: 414, y: 0, width: 390, height: 844 },
      environment: { colorScheme: "dark" },
    },
  ],
};

await writeFile(path, updated);''',
          'python': '''from dataclasses import replace
import open_golden
from open_golden import Environment, ImageEntry, OpenGoldenDocument, PixelRect, SceneType

path = "login_scene.png"
existing = open_golden.read_file(path)

new_entries = [
    ImageEntry(
        id="login-empty",
        name="Empty form",
        bounds=PixelRect(x=0, y=0, width=390, height=844),
    ),
    ImageEntry(
        id="login-dark",
        name="Dark mode",
        bounds=PixelRect(x=414, y=0, width=390, height=844),
        environment=Environment(color_scheme="dark"),
    ),
]

base = existing or OpenGoldenDocument(scene_type=SceneType.GOLDEN, name="Login States")
updated = replace(base, goldens=[*(base.goldens or ()), *new_entries])
open_golden.write_file(path, updated)''',
          'rust': '''use open_golden::{Environment, ImageEntry, OpenGoldenDocument, PixelRect, SceneType};

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let path = "login_scene.png";
    let mut doc = open_golden::read_file(path)?
        .unwrap_or_else(|| OpenGoldenDocument::new(SceneType::Golden));

    let goldens = doc.goldens.get_or_insert_with(Vec::new);
    goldens.push(ImageEntry {
        id: Some("login-empty".into()),
        name: Some("Empty form".into()),
        bounds: Some(PixelRect::new(0, 0, 390, 844)),
        ..Default::default()
    });
    goldens.push(ImageEntry {
        id: Some("login-dark".into()),
        name: Some("Dark mode".into()),
        bounds: Some(PixelRect::new(414, 0, 390, 844)),
        environment: Some(Environment {
            color_scheme: Some("dark".into()),
            ..Default::default()
        }),
        ..Default::default()
    });

    open_golden::write_file(path, &doc, false)?;
    Ok(())
}''',
          'dotnet': '''using System.Linq;
using OpenGolden;
using OpenGoldenApi = OpenGolden.OpenGolden;

const string path = "login_scene.png";
var existing = OpenGoldenApi.ReadFile(path)
    ?? new OpenGoldenDocument { SceneType = SceneType.Golden, Name = "Login States" };

var updated = existing with
{
    Goldens =
    [
        ..(existing.Goldens ?? []),
        new ImageEntry
        {
            Id = "login-empty",
            Name = "Empty form",
            Bounds = new PixelRect(0, 0, 390, 844),
        },
        new ImageEntry
        {
            Id = "login-dark",
            Name = "Dark mode",
            Bounds = new PixelRect(414, 0, 390, 844),
            Environment = new OpenGoldenEnvironment { ColorScheme = "dark" },
        },
    ],
};

OpenGoldenApi.WriteFile(path, updated);''',
        },
      ),
      DocsGoal(
        id: 'update-goldens',
        menuLabel: 'Update golden screenshots',
        title: 'Update golden screenshots in a scene',
        summary: 'Find an existing golden screenshot by its stable ID, update its bounds, description, or environment overrides after a layout change, and rewrite the metadata.',
        fileStem: 'update_goldens',
        notes: [
          'Keep entry IDs stable across updates so visual diff tools and review history can track each screenshot over time.',
          'OpenGolden only updates the "opengolden" chunk — after re-compositing your PNG pixels, write the updated bounds back to the same file.',
        ],
        snippets: {
          'dart': '''import 'dart:io';
import 'package:open_golden/open_golden.dart';

Future<void> main() async {
  final file = File('login_scene.png');
  final doc = await OpenGolden.readFile(file);
  if (doc == null) return;

  final updatedGoldens = [
    for (final entry in doc.goldens ?? const <ImageEntry>[])
      if (entry.id == 'login-dark')
        ImageEntry(
          id: entry.id,
          name: entry.name,
          description: 'Updated card padding and elevation',
          bounds: const PixelRect(x: 414, y: 0, width: 412, height: 892),
          environment: entry.environment,
          extensions: entry.extensions,
        )
      else
        entry,
  ];

  final updated = OpenGoldenDocument(
    sceneType: doc.sceneType,
    name: doc.name,
    description: doc.description,
    generator: doc.generator,
    testCase: doc.testCase,
    environment: doc.environment,
    goldens: updatedGoldens,
    extensions: doc.extensions,
  );

  await OpenGolden.writeFile(file, updated);
}''',
          'swift': '''import Foundation
import OpenGolden

let url = URL(fileURLWithPath: "login_scene.png")
guard let doc = try OpenGolden.read(contentsOf: url) else { exit(0) }

let updatedGoldens = (doc.goldens ?? []).map { entry -> ImageEntry in
    guard entry.id == "login-dark" else { return entry }
    return ImageEntry(
        id: entry.id,
        name: entry.name,
        description: "Updated card padding and elevation",
        bounds: PixelRect(x: 414, y: 0, width: 412, height: 892),
        environment: entry.environment,
        extensions: entry.extensions
    )
}

let updated = OpenGoldenDocument(
    sceneType: doc.sceneType,
    name: doc.name,
    description: doc.description,
    generator: doc.generator,
    testCase: doc.testCase,
    environment: doc.environment,
    goldens: updatedGoldens,
    extensions: doc.extensions
)

try OpenGolden.write(updated, to: url)''',
          'kotlin': '''import java.nio.file.Path
import org.opengolden.*

fun main() {
    val path = Path.of("login_scene.png")
    val doc = OpenGolden.readFile(path) ?: return

    val updatedGoldens = doc.goldens.orEmpty().map { entry ->
        if (entry.id == "login-dark") {
            entry.copy(
                description = "Updated card padding and elevation",
                bounds = PixelRect(x = 414, y = 0, width = 412, height = 892),
            )
        } else {
            entry
        }
    }

    OpenGolden.writeFile(path, doc.copy(goldens = updatedGoldens))
}''',
          'typescript': '''import { readFile, writeFile } from "open-golden";

const path = "login_scene.png";
const doc = await readFile(path);

if (doc) {
  const updated = {
    ...doc,
    goldens: (doc.goldens ?? []).map((entry) =>
      entry.id === "login-dark"
        ? {
            ...entry,
            description: "Updated card padding and elevation",
            bounds: { x: 414, y: 0, width: 412, height: 892 },
          }
        : entry,
    ),
  };

  await writeFile(path, updated);
}''',
          'python': '''from dataclasses import replace
import open_golden
from open_golden import PixelRect

path = "login_scene.png"
doc = open_golden.read_file(path)

if doc is not None:
    updated_goldens = [
        replace(
            entry,
            description="Updated card padding and elevation",
            bounds=PixelRect(x=414, y=0, width=412, height=892),
        )
        if entry.id == "login-dark"
        else entry
        for entry in (doc.goldens or ())
    ]
    open_golden.write_file(path, replace(doc, goldens=updated_goldens))''',
          'rust': '''use open_golden::PixelRect;

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let path = "login_scene.png";
    let Some(mut doc) = open_golden::read_file(path)? else {
        return Ok(());
    };

    if let Some(goldens) = doc.goldens.as_mut() {
        for entry in goldens.iter_mut() {
            if entry.id.as_deref() == Some("login-dark") {
                entry.description = Some("Updated card padding and elevation".into());
                entry.bounds = Some(PixelRect::new(414, 0, 412, 892));
            }
        }
    }

    open_golden::write_file(path, &doc, false)?;
    Ok(())
}''',
          'dotnet': '''using System.Linq;
using OpenGolden;
using OpenGoldenApi = OpenGolden.OpenGolden;

const string path = "login_scene.png";
var doc = OpenGoldenApi.ReadFile(path);
if (doc is null) return;

var updatedGoldens = (doc.Goldens ?? [])
    .Select(entry => entry.Id == "login-dark"
        ? entry with
        {
            Description = "Updated card padding and elevation",
            Bounds = new PixelRect(414, 0, 412, 892),
        }
        : entry)
    .ToList();

OpenGoldenApi.WriteFile(path, doc with { Goldens = updatedGoldens });''',
        },
      ),
      DocsGoal(
        id: 'remove-goldens',
        menuLabel: 'Remove golden screenshots',
        title: 'Remove golden screenshots from a scene',
        summary: 'Remove obsolete screenshot entries from a golden scene by ID, or strip the OpenGolden metadata chunk completely when converting back to a plain PNG.',
        fileStem: 'remove_goldens',
        notes: [
          'Removing entries by filtering goldens preserves all remaining entries and document-level metadata.',
          'If no golden entries remain — or if you want a clean PNG for publishing — call strip / stripFile to remove the "opengolden" chunk losslessly.',
        ],
        snippets: {
          'dart': '''import 'dart:io';
import 'package:open_golden/open_golden.dart';

Future<void> main() async {
  final file = File('login_scene.png');
  final doc = await OpenGolden.readFile(file);
  if (doc == null) return;

  final remaining = (doc.goldens ?? const <ImageEntry>[])
      .where((entry) => entry.id != 'login-legacy')
      .toList();

  if (remaining.isEmpty) {
    // No entries left — strip the OpenGolden chunk completely.
    await OpenGolden.stripFile(file);
    return;
  }

  final updated = OpenGoldenDocument(
    sceneType: doc.sceneType,
    name: doc.name,
    description: doc.description,
    generator: doc.generator,
    testCase: doc.testCase,
    environment: doc.environment,
    goldens: remaining,
    extensions: doc.extensions,
  );

  await OpenGolden.writeFile(file, updated);
}''',
          'swift': '''import Foundation
import OpenGolden

let url = URL(fileURLWithPath: "login_scene.png")
guard let doc = try OpenGolden.read(contentsOf: url) else { exit(0) }

let remaining = (doc.goldens ?? []).filter { \$0.id != "login-legacy" }

if remaining.isEmpty {
    // No entries left — strip the OpenGolden chunk completely.
    try OpenGolden.strip(at: url)
} else {
    let updated = OpenGoldenDocument(
        sceneType: doc.sceneType,
        name: doc.name,
        description: doc.description,
        generator: doc.generator,
        testCase: doc.testCase,
        environment: doc.environment,
        goldens: remaining,
        extensions: doc.extensions
    )
    try OpenGolden.write(updated, to: url)
}''',
          'kotlin': '''import java.nio.file.Path
import org.opengolden.OpenGolden

fun main() {
    val path = Path.of("login_scene.png")
    val doc = OpenGolden.readFile(path) ?: return

    val remaining = doc.goldens.orEmpty().filterNot { it.id == "login-legacy" }
    if (remaining.isEmpty()) {
        // No entries left — strip the OpenGolden chunk completely.
        OpenGolden.stripFile(path)
        return
    }

    OpenGolden.writeFile(path, doc.copy(goldens = remaining))
}''',
          'typescript': '''import { readFile, stripFile, writeFile } from "open-golden";

const path = "login_scene.png";
const doc = await readFile(path);

if (doc) {
  const remaining = (doc.goldens ?? []).filter(
    (entry) => entry.id !== "login-legacy",
  );

  if (remaining.length === 0) {
    // No entries left — strip the OpenGolden chunk completely.
    await stripFile(path);
  } else {
    await writeFile(path, { ...doc, goldens: remaining });
  }
}''',
          'python': '''from dataclasses import replace
import open_golden

path = "login_scene.png"
doc = open_golden.read_file(path)

if doc is not None:
    remaining = [e for e in (doc.goldens or ()) if e.id != "login-legacy"]
    if not remaining:
        # No entries left — strip the OpenGolden chunk completely.
        open_golden.strip_file(path)
    else:
        open_golden.write_file(path, replace(doc, goldens=remaining))''',
          'rust': '''use open_golden;

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let path = "login_scene.png";
    let Some(mut doc) = open_golden::read_file(path)? else {
        return Ok(());
    };

    if let Some(goldens) = doc.goldens.as_mut() {
        goldens.retain(|entry| entry.id.as_deref() != Some("login-legacy"));
        if goldens.is_empty() {
            // No entries left — strip the OpenGolden chunk completely.
            open_golden::strip_file(path)?;
            return Ok(());
        }
    }

    open_golden::write_file(path, &doc, false)?;
    Ok(())
}''',
          'dotnet': '''using System.Linq;
using OpenGoldenApi = OpenGolden.OpenGolden;

const string path = "login_scene.png";
var doc = OpenGoldenApi.ReadFile(path);
if (doc is null) return;

var remaining = (doc.Goldens ?? [])
    .Where(entry => entry.Id != "login-legacy")
    .ToList();

if (remaining.Count == 0)
{
    // No entries left — strip the OpenGolden chunk completely.
    OpenGoldenApi.StripFile(path);
    return;
}

OpenGoldenApi.WriteFile(path, doc with { Goldens = remaining });''',
        },
      ),
      DocsGoal(
        id: 'create-candidate',
        menuLabel: 'Create a test candidate',
        title: 'Create a test candidate scene',
        summary: 'Tag a newly captured test screenshot as a candidate scene with generator, testCase, and environment metadata so your test runner or CI reviewer can compare it against the baseline golden.',
        fileStem: 'create_candidate',
        notes: [
          'Candidate scenes use sceneType = candidate and populate the candidates array (never goldens, passes, or failures).',
          'Recording hostOs separately from simulatedPlatform helps diagnose cross-OS font rasterization differences in CI.',
          'Each candidate\'s id should match the corresponding golden\'s id so diff tools can pair them automatically.',
        ],
        snippets: {
          'dart': '''import 'dart:io';
import 'package:open_golden/open_golden.dart';

Future<void> main() async {
  const candidateDoc = OpenGoldenDocument(
    sceneType: SceneType.candidate,
    name: 'Checkout Summary Candidate',
    createdAt: '2026-04-12T18:30:00Z',
    generator: Generator(
      name: 'flutter_test_goldens',
      version: '0.2.0',
      framework: 'flutter',
      frameworkVersion: '3.29.0',
    ),
    testCase: TestCase(
      file: 'test/checkout/summary_golden_test.dart',
      suite: 'CheckoutSummary',
      name: 'renders order total and CTA',
    ),
    environment: Environment(
      hostOs: 'linux',
      simulatedPlatform: 'ios',
      device: 'iPhone 16 Pro',
      devicePixelRatio: 3.0,
      colorScheme: 'light',
      locale: 'en-US',
      textDirection: OpenGoldenTextDirection.ltr,
    ),
    candidates: [
      ImageEntry(
        id: 'checkout-summary',
        bounds: PixelRect(x: 0, y: 0, width: 390, height: 844),
      ),
    ],
  );

  await OpenGolden.writeFile(File('checkout_candidate.png'), candidateDoc);
}''',
          'swift': '''import Foundation
import OpenGolden

let candidateDoc = OpenGoldenDocument(
    sceneType: .candidate,
    name: "Checkout Summary Candidate",
    createdAt: "2026-04-12T18:30:00Z",
    generator: Generator(
        name: "swift-snapshot-testing",
        version: "1.17.0",
        framework: "swiftui",
        frameworkVersion: "6.0"
    ),
    testCase: TestCase(
        file: "Tests/Checkout/SummarySnapshotTests.swift",
        suite: "SummarySnapshotTests",
        name: "testOrderTotalAndCTA"
    ),
    environment: Environment(
        hostOs: "macos",
        simulatedPlatform: "ios",
        device: "iPhone 16 Pro",
        devicePixelRatio: 3.0,
        colorScheme: "light",
        locale: "en-US",
        textDirection: .ltr
    ),
    candidates: [
        ImageEntry(
            id: "checkout-summary",
            bounds: PixelRect(x: 0, y: 0, width: 390, height: 844)
        ),
    ]
)

try OpenGolden.write(candidateDoc, to: URL(fileURLWithPath: "checkout_candidate.png"))''',
          'kotlin': '''import java.nio.file.Path
import org.opengolden.*

fun main() {
    val candidateDoc = OpenGoldenDocument(
        sceneType = SceneType.CANDIDATE,
        name = "Checkout Summary Candidate",
        createdAt = "2026-04-12T18:30:00Z",
        generator = Generator(
            name = "paparazzi",
            version = "1.3.4",
            framework = "jetpack-compose",
            frameworkVersion = "1.7.0",
        ),
        testCase = TestCase(
            file = "src/test/kotlin/CheckoutSummaryTest.kt",
            suite = "CheckoutSummaryTest",
            name = "rendersOrderTotalAndCta",
        ),
        environment = Environment(
            hostOs = "linux",
            simulatedPlatform = "android",
            device = "Pixel 9",
            devicePixelRatio = 2.625,
            colorScheme = "light",
            locale = "en-US",
            textDirection = TextDirection.LTR,
        ),
        candidates = listOf(
            ImageEntry(
                id = "checkout-summary",
                bounds = PixelRect(x = 0, y = 0, width = 412, height = 915),
            ),
        ),
    )

    OpenGolden.writeFile(Path.of("checkout_candidate.png"), candidateDoc)
}''',
          'typescript': '''import { writeFile, type OpenGoldenDocument } from "open-golden";

const candidateDoc: OpenGoldenDocument = {
  schemaVersion: "0.1.0",
  sceneType: "candidate",
  name: "Checkout Summary Candidate",
  createdAt: "2026-04-12T18:30:00Z",
  generator: {
    name: "playwright",
    version: "1.52.0",
    framework: "web",
  },
  testCase: {
    file: "tests/checkout/summary.spec.ts",
    suite: "CheckoutSummary",
    name: "renders order total and CTA",
  },
  environment: {
    hostOs: "linux",
    simulatedPlatform: "web",
    device: "Desktop 1440p",
    devicePixelRatio: 2,
    colorScheme: "light",
    locale: "en-US",
    textDirection: "ltr",
  },
  candidates: [
    {
      id: "checkout-summary",
      bounds: { x: 0, y: 0, width: 720, height: 900 },
    },
  ],
};

await writeFile("checkout_candidate.png", candidateDoc);''',
          'python': '''import open_golden
from open_golden import (
    Environment,
    Generator,
    ImageEntry,
    OpenGoldenDocument,
    PixelRect,
    SceneType,
    TestCase,
    TextDirection,
)

candidate_doc = OpenGoldenDocument(
    scene_type=SceneType.CANDIDATE,
    name="Checkout Summary Candidate",
    created_at="2026-04-12T18:30:00Z",
    generator=Generator(
        name="pytest-visual",
        version="0.9.0",
        framework="playwright",
        framework_version="1.52.0",
    ),
    test_case=TestCase(
        file="tests/checkout/test_summary.py",
        suite="TestCheckoutSummary",
        name="test_renders_order_total_and_cta",
    ),
    environment=Environment(
        host_os="linux",
        simulated_platform="web",
        device="Chromium Headless",
        device_pixel_ratio=2.0,
        color_scheme="light",
        locale="en-US",
        text_direction=TextDirection.LTR,
    ),
    candidates=[
        ImageEntry(
            id="checkout-summary",
            bounds=PixelRect(x=0, y=0, width=720, height=900),
        ),
    ],
)

open_golden.write_file("checkout_candidate.png", candidate_doc)''',
          'rust': '''use open_golden::{
    Environment, Generator, ImageEntry, OpenGoldenDocument, PixelRect, SceneType, TestCase,
    TextDirection,
};

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mut doc = OpenGoldenDocument::new(SceneType::Candidate);
    doc.name = Some("Checkout Summary Candidate".into());
    doc.created_at = Some("2026-04-12T18:30:00Z".into());
    doc.generator = Some(Generator {
        name: Some("egui-golden".into()),
        version: Some("0.4.0".into()),
        framework: Some("egui".into()),
        framework_version: Some("0.31.0".into()),
    });
    doc.test_case = Some(TestCase {
        file: Some("tests/checkout_summary.rs".into()),
        suite: Some("checkout_summary".into()),
        name: Some("renders_order_total_and_cta".into()),
    });
    doc.environment = Some(Environment {
        host_os: Some("linux".into()),
        simulated_platform: Some("desktop".into()),
        device_pixel_ratio: Some(2.0),
        color_scheme: Some("light".into()),
        locale: Some("en-US".into()),
        text_direction: Some(TextDirection::Ltr),
        ..Default::default()
    });
    doc.candidates = Some(vec![ImageEntry {
        id: Some("checkout-summary".into()),
        bounds: Some(PixelRect::new(0, 0, 720, 900)),
        ..Default::default()
    }]);

    open_golden::write_file("checkout_candidate.png", &doc, false)?;
    Ok(())
}''',
          'dotnet': '''using OpenGolden;
using OpenGoldenApi = OpenGolden.OpenGolden;

var candidateDoc = new OpenGoldenDocument
{
    SceneType = SceneType.Candidate,
    Name = "Checkout Summary Candidate",
    CreatedAt = "2026-04-12T18:30:00Z",
    Generator = new Generator
    {
        Name = "Verify.OpenGolden",
        Version = "1.1.0",
        Framework = "avalonia",
        FrameworkVersion = "11.2.0",
    },
    TestCase = new TestCase
    {
        File = "Tests/Checkout/SummaryTests.cs",
        Suite = "SummaryTests",
        Name = "RendersOrderTotalAndCta",
    },
    Environment = new OpenGoldenEnvironment
    {
        HostOs = "windows",
        SimulatedPlatform = "windows",
        Device = "Surface Laptop",
        DevicePixelRatio = 2.0,
        ColorScheme = "light",
        Locale = "en-US",
        TextDirection = TextDirection.Ltr,
    },
    Candidates =
    [
        new ImageEntry
        {
            Id = "checkout-summary",
            Bounds = new PixelRect(0, 0, 720, 900),
        },
    ],
};

OpenGoldenApi.WriteFile("checkout_candidate.png", candidateDoc);''',
        },
      ),
      DocsGoal(
        id: 'report-failures',
        menuLabel: 'Report golden failures',
        title: 'Report golden failures',
        summary: 'Bundle passing screenshots alongside detailed FailureEntry diagnostics — mismatch reason, pixel counts, diff ratio, and golden/candidate/diff ImageEntry bounds — inside a single failure PNG.',
        fileStem: 'report_failures',
        notes: [
          'Failure scenes use sceneType = failure and populate passes and/or failures (all IDs across both arrays combined must be unique).',
          'golden, candidate, diffAbsolute, and diffRelative are ImageEntry objects so each sub-image can carry its own bounds and environment (e.g. macOS golden vs. Linux CI candidate).',
          'Supported failure reasons: pixel_mismatch, size_mismatch, missing_golden, missing_candidate, extra_candidate, and other.',
        ],
        snippets: {
          'dart': '''import 'dart:io';
import 'package:open_golden/open_golden.dart';

Future<void> main() async {
  const failureDoc = OpenGoldenDocument(
    sceneType: SceneType.failure,
    name: 'Checkout Failures',
    passes: [
      ImageEntry(
        id: 'checkout-empty',
        bounds: PixelRect(x: 0, y: 0, width: 400, height: 500),
      ),
    ],
    failures: [
      FailureEntry(
        id: 'checkout-summary',
        reason: FailureReason.pixelMismatch,
        diffPixels: 148,
        totalPixels: 200000,
        diffRatio: 0.00074,
        tolerance: 0.0,
        expectedSize: PixelSize(width: 400, height: 500),
        actualSize: PixelSize(width: 400, height: 500),
        message: 'Pay button shadow shifted by 2px',
        golden: ImageEntry(
          bounds: PixelRect(x: 0, y: 520, width: 400, height: 500),
          environment: Environment(hostOs: 'macos'),
        ),
        candidate: ImageEntry(
          bounds: PixelRect(x: 420, y: 520, width: 400, height: 500),
          environment: Environment(hostOs: 'linux'),
        ),
        diffAbsolute: ImageEntry(
          bounds: PixelRect(x: 840, y: 520, width: 400, height: 500),
        ),
      ),
    ],
  );

  await OpenGolden.writeFile(File('checkout_failure.png'), failureDoc);
}''',
          'swift': '''import Foundation
import OpenGolden

let failureDoc = OpenGoldenDocument(
    sceneType: .failure,
    name: "Checkout Failures",
    passes: [
        ImageEntry(
            id: "checkout-empty",
            bounds: PixelRect(x: 0, y: 0, width: 400, height: 500)
        ),
    ],
    failures: [
        FailureEntry(
            id: "checkout-summary",
            reason: .pixelMismatch,
            diffPixels: 148,
            totalPixels: 200_000,
            diffRatio: 0.00074,
            tolerance: 0.0,
            expectedSize: PixelSize(width: 400, height: 500),
            actualSize: PixelSize(width: 400, height: 500),
            message: "Pay button shadow shifted by 2px",
            golden: ImageEntry(
                bounds: PixelRect(x: 0, y: 520, width: 400, height: 500),
                environment: Environment(hostOs: "macos")
            ),
            candidate: ImageEntry(
                bounds: PixelRect(x: 420, y: 520, width: 400, height: 500),
                environment: Environment(hostOs: "linux")
            ),
            diffAbsolute: ImageEntry(
                bounds: PixelRect(x: 840, y: 520, width: 400, height: 500)
            )
        ),
    ]
)

try OpenGolden.write(failureDoc, to: URL(fileURLWithPath: "checkout_failure.png"))''',
          'kotlin': '''import java.nio.file.Path
import org.opengolden.*

fun main() {
    val failureDoc = OpenGoldenDocument(
        sceneType = SceneType.FAILURE,
        name = "Checkout Failures",
        passes = listOf(
            ImageEntry(
                id = "checkout-empty",
                bounds = PixelRect(x = 0, y = 0, width = 400, height = 500),
            ),
        ),
        failures = listOf(
            FailureEntry(
                id = "checkout-summary",
                reason = FailureReason.PIXEL_MISMATCH,
                diffPixels = 148L,
                totalPixels = 200_000L,
                diffRatio = 0.00074,
                tolerance = 0.0,
                expectedSize = PixelSize(width = 400, height = 500),
                actualSize = PixelSize(width = 400, height = 500),
                message = "Pay button shadow shifted by 2px",
                golden = ImageEntry(
                    bounds = PixelRect(x = 0, y = 520, width = 400, height = 500),
                    environment = Environment(hostOs = "macos"),
                ),
                candidate = ImageEntry(
                    bounds = PixelRect(x = 420, y = 520, width = 400, height = 500),
                    environment = Environment(hostOs = "linux"),
                ),
                diffAbsolute = ImageEntry(
                    bounds = PixelRect(x = 840, y = 520, width = 400, height = 500),
                ),
            ),
        ),
    )

    OpenGolden.writeFile(Path.of("checkout_failure.png"), failureDoc)
}''',
          'typescript': '''import { writeFile, type OpenGoldenDocument } from "open-golden";

const failureDoc: OpenGoldenDocument = {
  schemaVersion: "0.1.0",
  sceneType: "failure",
  name: "Checkout Failures",
  passes: [
    {
      id: "checkout-empty",
      bounds: { x: 0, y: 0, width: 400, height: 500 },
    },
  ],
  failures: [
    {
      id: "checkout-summary",
      reason: "pixel_mismatch",
      diffPixels: 148,
      totalPixels: 200_000,
      diffRatio: 0.00074,
      tolerance: 0.0,
      expectedSize: { width: 400, height: 500 },
      actualSize: { width: 400, height: 500 },
      message: "Pay button shadow shifted by 2px",
      golden: {
        bounds: { x: 0, y: 520, width: 400, height: 500 },
        environment: { hostOs: "macos" },
      },
      candidate: {
        bounds: { x: 420, y: 520, width: 400, height: 500 },
        environment: { hostOs: "linux" },
      },
      diffAbsolute: {
        bounds: { x: 840, y: 520, width: 400, height: 500 },
      },
    },
  ],
};

await writeFile("checkout_failure.png", failureDoc);''',
          'python': '''import open_golden
from open_golden import (
    Environment,
    FailureEntry,
    FailureReason,
    ImageEntry,
    OpenGoldenDocument,
    PixelRect,
    PixelSize,
    SceneType,
)

failure_doc = OpenGoldenDocument(
    scene_type=SceneType.FAILURE,
    name="Checkout Failures",
    passes=[
        ImageEntry(
            id="checkout-empty",
            bounds=PixelRect(x=0, y=0, width=400, height=500),
        ),
    ],
    failures=[
        FailureEntry(
            id="checkout-summary",
            reason=FailureReason.PIXEL_MISMATCH,
            diff_pixels=148,
            total_pixels=200_000,
            diff_ratio=0.00074,
            tolerance=0.0,
            expected_size=PixelSize(width=400, height=500),
            actual_size=PixelSize(width=400, height=500),
            message="Pay button shadow shifted by 2px",
            golden=ImageEntry(
                bounds=PixelRect(x=0, y=520, width=400, height=500),
                environment=Environment(host_os="macos"),
            ),
            candidate=ImageEntry(
                bounds=PixelRect(x=420, y=520, width=400, height=500),
                environment=Environment(host_os="linux"),
            ),
            diff_absolute=ImageEntry(
                bounds=PixelRect(x=840, y=520, width=400, height=500),
            ),
        ),
    ],
)

open_golden.write_file("checkout_failure.png", failure_doc)''',
          'rust': '''use open_golden::{
    Environment, FailureEntry, FailureReason, ImageEntry, OpenGoldenDocument, PixelRect,
    PixelSize, SceneType,
};

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mut doc = OpenGoldenDocument::new(SceneType::Failure);
    doc.name = Some("Checkout Failures".into());
    doc.passes = Some(vec![ImageEntry {
        id: Some("checkout-empty".into()),
        bounds: Some(PixelRect::new(0, 0, 400, 500)),
        ..Default::default()
    }]);

    let mut failure = FailureEntry::new("checkout-summary");
    failure.reason = Some(FailureReason::PixelMismatch);
    failure.diff_pixels = Some(148);
    failure.total_pixels = Some(200_000);
    failure.diff_ratio = Some(0.00074);
    failure.tolerance = Some(0.0);
    failure.expected_size = Some(PixelSize::new(400, 500));
    failure.actual_size = Some(PixelSize::new(400, 500));
    failure.message = Some("Pay button shadow shifted by 2px".into());
    failure.golden = Some(ImageEntry {
        bounds: Some(PixelRect::new(0, 520, 400, 500)),
        environment: Some(Environment {
            host_os: Some("macos".into()),
            ..Default::default()
        }),
        ..Default::default()
    });
    failure.candidate = Some(ImageEntry {
        bounds: Some(PixelRect::new(420, 520, 400, 500)),
        environment: Some(Environment {
            host_os: Some("linux".into()),
            ..Default::default()
        }),
        ..Default::default()
    });
    failure.diff_absolute = Some(ImageEntry {
        bounds: Some(PixelRect::new(840, 520, 400, 500)),
        ..Default::default()
    });
    doc.failures = Some(vec![failure]);

    open_golden::write_file("checkout_failure.png", &doc, false)?;
    Ok(())
}''',
          'dotnet': '''using OpenGolden;
using OpenGoldenApi = OpenGolden.OpenGolden;

var failureDoc = new OpenGoldenDocument
{
    SceneType = SceneType.Failure,
    Name = "Checkout Failures",
    Passes =
    [
        new ImageEntry
        {
            Id = "checkout-empty",
            Bounds = new PixelRect(0, 0, 400, 500),
        },
    ],
    Failures =
    [
        new FailureEntry
        {
            Id = "checkout-summary",
            Reason = FailureReason.PixelMismatch,
            DiffPixels = 148,
            TotalPixels = 200_000,
            DiffRatio = 0.00074,
            Tolerance = 0.0,
            ExpectedSize = new PixelSize(400, 500),
            ActualSize = new PixelSize(400, 500),
            Message = "Pay button shadow shifted by 2px",
            Golden = new ImageEntry
            {
                Bounds = new PixelRect(0, 520, 400, 500),
                Environment = new OpenGoldenEnvironment { HostOs = "macos" },
            },
            Candidate = new ImageEntry
            {
                Bounds = new PixelRect(420, 520, 400, 500),
                Environment = new OpenGoldenEnvironment { HostOs = "linux" },
            },
            DiffAbsolute = new ImageEntry
            {
                Bounds = new PixelRect(840, 520, 400, 500),
            },
        },
    ],
};

OpenGoldenApi.WriteFile("checkout_failure.png", failureDoc);''',
        },
      ),
    ],
  ),
  DocsGoalGroup(
    title: 'Extensions',
    goals: [
      DocsGoal(
        id: 'add-semantic-bounds',
        menuLabel: 'Add semantic bounds',
        title: 'Add semantic bounds',
        summary: 'Attach accessibility and semantics bounding boxes to a golden image using a namespaced extension key so reviewers and tests can verify invisible roles, labels, and hit targets alongside the pixels.',
        fileStem: 'add_semantic_bounds',
        notes: [
          'Use reverse-DNS extension keys (for example, "com.example.semantics") so independent tools never collide; the "org.opengolden.*" namespace is reserved for future official extensions.',
          'Express semantic rectangles in physical PNG canvas pixels with top-left origin (0, 0) so viewers can overlay them directly on the screenshot.',
          'Readers safely ignore unknown extension keys, keeping your PNG fully compatible with every OpenGolden tool.',
        ],
        snippets: {
          'dart': '''import 'dart:io';
import 'package:open_golden/open_golden.dart';

Future<void> main() async {
  const doc = OpenGoldenDocument(
    sceneType: SceneType.golden,
    goldens: [
      ImageEntry(
        id: 'pay-button',
        bounds: PixelRect(x: 0, y: 0, width: 390, height: 180),
        extensions: {
          'com.example.semantics': {
            'nodes': [
              {
                'role': 'button',
                'label': 'Pay \\\$24.00',
                'bounds': {'x': 24, 'y': 64, 'width': 342, 'height': 52},
              },
              {
                'role': 'text',
                'label': 'Includes tax and shipping',
                'bounds': {'x': 24, 'y': 128, 'width': 342, 'height': 20},
              },
            ],
          },
        },
      ),
    ],
  );

  await OpenGolden.writeFile(File('pay_button.png'), doc);
}''',
          'swift': '''import Foundation
import OpenGolden

let doc = OpenGoldenDocument(
    sceneType: .golden,
    goldens: [
        ImageEntry(
            id: "pay-button",
            bounds: PixelRect(x: 0, y: 0, width: 390, height: 180),
            extensions: [
                "com.example.semantics": .object([
                    "nodes": .array([
                        .object([
                            "role": .string("button"),
                            "label": .string("Pay \$24.00"),
                            "bounds": .object([
                                "x": .integer(24),
                                "y": .integer(64),
                                "width": .integer(342),
                                "height": .integer(52),
                            ]),
                        ]),
                        .object([
                            "role": .string("text"),
                            "label": .string("Includes tax and shipping"),
                            "bounds": .object([
                                "x": .integer(24),
                                "y": .integer(128),
                                "width": .integer(342),
                                "height": .integer(20),
                            ]),
                        ]),
                    ]),
                ]),
            ]
        ),
    ]
)

try OpenGolden.write(doc, to: URL(fileURLWithPath: "pay_button.png"))''',
          'kotlin': '''import java.nio.file.Path
import org.opengolden.*

fun main() {
    val doc = OpenGoldenDocument(
        sceneType = SceneType.GOLDEN,
        goldens = listOf(
            ImageEntry(
                id = "pay-button",
                bounds = PixelRect(x = 0, y = 0, width = 390, height = 180),
                extensions = mapOf(
                    "com.example.semantics" to JsonObject(
                        mapOf(
                            "nodes" to JsonArray(
                                listOf(
                                    JsonObject(
                                        mapOf(
                                            "role" to JsonString("button"),
                                            "label" to JsonString("Pay \$24.00"),
                                            "bounds" to PixelRect(24, 64, 342, 52).toJson(),
                                        ),
                                    ),
                                    JsonObject(
                                        mapOf(
                                            "role" to JsonString("text"),
                                            "label" to JsonString("Includes tax and shipping"),
                                            "bounds" to PixelRect(24, 128, 342, 20).toJson(),
                                        ),
                                    ),
                                ),
                            ),
                        ),
                    ),
                ),
            ),
        ),
    )

    OpenGolden.writeFile(Path.of("pay_button.png"), doc)
}''',
          'typescript': '''import { writeFile, type OpenGoldenDocument } from "open-golden";

const doc: OpenGoldenDocument = {
  schemaVersion: "0.1.0",
  sceneType: "golden",
  goldens: [
    {
      id: "pay-button",
      bounds: { x: 0, y: 0, width: 390, height: 180 },
      extensions: {
        "com.example.semantics": {
          nodes: [
            {
              role: "button",
              label: "Pay \$24.00",
              bounds: { x: 24, y: 64, width: 342, height: 52 },
            },
            {
              role: "text",
              label: "Includes tax and shipping",
              bounds: { x: 24, y: 128, width: 342, height: 20 },
            },
          ],
        },
      },
    },
  ],
};

await writeFile("pay_button.png", doc);''',
          'python': '''import open_golden
from open_golden import ImageEntry, OpenGoldenDocument, PixelRect, SceneType

doc = OpenGoldenDocument(
    scene_type=SceneType.GOLDEN,
    goldens=[
        ImageEntry(
            id="pay-button",
            bounds=PixelRect(x=0, y=0, width=390, height=180),
            extensions={
                "com.example.semantics": {
                    "nodes": [
                        {
                            "role": "button",
                            "label": "Pay \$24.00",
                            "bounds": {"x": 24, "y": 64, "width": 342, "height": 52},
                        },
                        {
                            "role": "text",
                            "label": "Includes tax and shipping",
                            "bounds": {"x": 24, "y": 128, "width": 342, "height": 20},
                        },
                    ],
                },
            },
        ),
    ],
)

open_golden.write_file("pay_button.png", doc)''',
          'rust': '''use std::collections::BTreeMap;
use open_golden::{ImageEntry, JsonValue, OpenGoldenDocument, PixelRect, SceneType};

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mut button_node = BTreeMap::new();
    button_node.insert("role".into(), JsonValue::String("button".into()));
    button_node.insert("label".into(), JsonValue::String("Pay \$24.00".into()));
    button_node.insert("bounds".into(), PixelRect::new(24, 64, 342, 52).to_json());

    let mut semantics = BTreeMap::new();
    semantics.insert(
        "nodes".into(),
        JsonValue::Array(vec![JsonValue::Object(button_node)]),
    );

    let mut extensions = BTreeMap::new();
    extensions.insert("com.example.semantics".into(), JsonValue::Object(semantics));

    let mut doc = OpenGoldenDocument::new(SceneType::Golden);
    doc.goldens = Some(vec![ImageEntry {
        id: Some("pay-button".into()),
        bounds: Some(PixelRect::new(0, 0, 390, 180)),
        extensions: Some(extensions),
        ..Default::default()
    }]);

    open_golden::write_file("pay_button.png", &doc, false)?;
    Ok(())
}''',
          'dotnet': '''using System.Collections.Generic;
using System.Text.Json.Nodes;
using OpenGolden;
using OpenGoldenApi = OpenGolden.OpenGolden;

var doc = new OpenGoldenDocument
{
    SceneType = SceneType.Golden,
    Goldens =
    [
        new ImageEntry
        {
            Id = "pay-button",
            Bounds = new PixelRect(0, 0, 390, 180),
            Extensions = new Dictionary<string, JsonNode?>
            {
                ["com.example.semantics"] = new JsonObject
                {
                    ["nodes"] = new JsonArray(
                        new JsonObject
                        {
                            ["role"] = "button",
                            ["label"] = "Pay \$24.00",
                            ["bounds"] = new PixelRect(24, 64, 342, 52).ToJsonObject(),
                        },
                        new JsonObject
                        {
                            ["role"] = "text",
                            ["label"] = "Includes tax and shipping",
                            ["bounds"] = new PixelRect(24, 128, 342, 20).ToJsonObject(),
                        }
                    ),
                },
            },
        },
    ],
};

OpenGoldenApi.WriteFile("pay_button.png", doc);''',
        },
      ),
      DocsGoal(
        id: 'add-focus-bounds',
        menuLabel: 'Add focus bounds',
        title: 'Add focus bounds',
        summary: 'Record keyboard focusable regions, traversal order, and the currently focused control in an entry\'s extensions map so focus regressions are visible even when focus rings are subtle.',
        fileStem: 'add_focus_bounds',
        notes: [
          'Store focus bounds under a reverse-DNS extension key (such as "com.example.focus") on each ImageEntry.',
          'Capturing both traversal order and activeId lets review tools draw the full tab order and highlight the active focus target.',
          'Use physical PNG canvas pixels (x, y, width, height) matching the screenshot bounds.',
        ],
        snippets: {
          'dart': '''import 'dart:io';
import 'package:open_golden/open_golden.dart';

Future<void> main() async {
  const doc = OpenGoldenDocument(
    sceneType: SceneType.golden,
    goldens: [
      ImageEntry(
        id: 'login-focused',
        bounds: PixelRect(x: 0, y: 0, width: 390, height: 320),
        extensions: {
          'com.example.focus': {
            'activeId': 'email-input',
            'nodes': [
              {
                'id': 'email-input',
                'order': 1,
                'hasFocus': true,
                'bounds': {'x': 24, 'y': 72, 'width': 342, 'height': 48},
              },
              {
                'id': 'password-input',
                'order': 2,
                'hasFocus': false,
                'bounds': {'x': 24, 'y': 136, 'width': 342, 'height': 48},
              },
              {
                'id': 'submit-button',
                'order': 3,
                'hasFocus': false,
                'bounds': {'x': 24, 'y': 208, 'width': 342, 'height': 52},
              },
            ],
          },
        },
      ),
    ],
  );

  await OpenGolden.writeFile(File('login_focus.png'), doc);
}''',
          'swift': '''import Foundation
import OpenGolden

let doc = OpenGoldenDocument(
    sceneType: .golden,
    goldens: [
        ImageEntry(
            id: "login-focused",
            bounds: PixelRect(x: 0, y: 0, width: 390, height: 320),
            extensions: [
                "com.example.focus": .object([
                    "activeId": .string("email-input"),
                    "nodes": .array([
                        .object([
                            "id": .string("email-input"),
                            "order": .integer(1),
                            "hasFocus": .bool(true),
                            "bounds": PixelRect(x: 24, y: 72, width: 342, height: 48).toJSONValue(),
                        ]),
                        .object([
                            "id": .string("password-input"),
                            "order": .integer(2),
                            "hasFocus": .bool(false),
                            "bounds": PixelRect(x: 24, y: 136, width: 342, height: 48).toJSONValue(),
                        ]),
                        .object([
                            "id": .string("submit-button"),
                            "order": .integer(3),
                            "hasFocus": .bool(false),
                            "bounds": PixelRect(x: 24, y: 208, width: 342, height: 52).toJSONValue(),
                        ]),
                    ]),
                ]),
            ]
        ),
    ]
)

try OpenGolden.write(doc, to: URL(fileURLWithPath: "login_focus.png"))''',
          'kotlin': '''import java.nio.file.Path
import org.opengolden.*

fun main() {
    val doc = OpenGoldenDocument(
        sceneType = SceneType.GOLDEN,
        goldens = listOf(
            ImageEntry(
                id = "login-focused",
                bounds = PixelRect(x = 0, y = 0, width = 390, height = 320),
                extensions = mapOf(
                    "com.example.focus" to JsonObject(
                        mapOf(
                            "activeId" to JsonString("email-input"),
                            "nodes" to JsonArray(
                                listOf(
                                    JsonObject(
                                        mapOf(
                                            "id" to JsonString("email-input"),
                                            "order" to JsonLong(1),
                                            "hasFocus" to JsonBool(true),
                                            "bounds" to PixelRect(24, 72, 342, 48).toJson(),
                                        ),
                                    ),
                                    JsonObject(
                                        mapOf(
                                            "id" to JsonString("password-input"),
                                            "order" to JsonLong(2),
                                            "hasFocus" to JsonBool(false),
                                            "bounds" to PixelRect(24, 136, 342, 48).toJson(),
                                        ),
                                    ),
                                    JsonObject(
                                        mapOf(
                                            "id" to JsonString("submit-button"),
                                            "order" to JsonLong(3),
                                            "hasFocus" to JsonBool(false),
                                            "bounds" to PixelRect(24, 208, 342, 52).toJson(),
                                        ),
                                    ),
                                ),
                            ),
                        ),
                    ),
                ),
            ),
        ),
    )

    OpenGolden.writeFile(Path.of("login_focus.png"), doc)
}''',
          'typescript': '''import { writeFile, type OpenGoldenDocument } from "open-golden";

const doc: OpenGoldenDocument = {
  schemaVersion: "0.1.0",
  sceneType: "golden",
  goldens: [
    {
      id: "login-focused",
      bounds: { x: 0, y: 0, width: 390, height: 320 },
      extensions: {
        "com.example.focus": {
          activeId: "email-input",
          nodes: [
            {
              id: "email-input",
              order: 1,
              hasFocus: true,
              bounds: { x: 24, y: 72, width: 342, height: 48 },
            },
            {
              id: "password-input",
              order: 2,
              hasFocus: false,
              bounds: { x: 24, y: 136, width: 342, height: 48 },
            },
            {
              id: "submit-button",
              order: 3,
              hasFocus: false,
              bounds: { x: 24, y: 208, width: 342, height: 52 },
            },
          ],
        },
      },
    },
  ],
};

await writeFile("login_focus.png", doc);''',
          'python': '''import open_golden
from open_golden import ImageEntry, OpenGoldenDocument, PixelRect, SceneType

doc = OpenGoldenDocument(
    scene_type=SceneType.GOLDEN,
    goldens=[
        ImageEntry(
            id="login-focused",
            bounds=PixelRect(x=0, y=0, width=390, height=320),
            extensions={
                "com.example.focus": {
                    "activeId": "email-input",
                    "nodes": [
                        {
                            "id": "email-input",
                            "order": 1,
                            "hasFocus": True,
                            "bounds": {"x": 24, "y": 72, "width": 342, "height": 48},
                        },
                        {
                            "id": "password-input",
                            "order": 2,
                            "hasFocus": False,
                            "bounds": {"x": 24, "y": 136, "width": 342, "height": 48},
                        },
                        {
                            "id": "submit-button",
                            "order": 3,
                            "hasFocus": False,
                            "bounds": {"x": 24, "y": 208, "width": 342, "height": 52},
                        },
                    ],
                },
            },
        ),
    ],
)

open_golden.write_file("login_focus.png", doc)''',
          'rust': '''use std::collections::BTreeMap;
use open_golden::{ImageEntry, JsonValue, OpenGoldenDocument, PixelRect, SceneType};

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mut email_node = BTreeMap::new();
    email_node.insert("id".into(), JsonValue::String("email-input".into()));
    email_node.insert("order".into(), JsonValue::Integer(1));
    email_node.insert("hasFocus".into(), JsonValue::Bool(true));
    email_node.insert("bounds".into(), PixelRect::new(24, 72, 342, 48).to_json());

    let mut submit_node = BTreeMap::new();
    submit_node.insert("id".into(), JsonValue::String("submit-button".into()));
    submit_node.insert("order".into(), JsonValue::Integer(2));
    submit_node.insert("hasFocus".into(), JsonValue::Bool(false));
    submit_node.insert("bounds".into(), PixelRect::new(24, 208, 342, 52).to_json());

    let mut focus = BTreeMap::new();
    focus.insert("activeId".into(), JsonValue::String("email-input".into()));
    focus.insert(
        "nodes".into(),
        JsonValue::Array(vec![
            JsonValue::Object(email_node),
            JsonValue::Object(submit_node),
        ]),
    );

    let mut extensions = BTreeMap::new();
    extensions.insert("com.example.focus".into(), JsonValue::Object(focus));

    let mut doc = OpenGoldenDocument::new(SceneType::Golden);
    doc.goldens = Some(vec![ImageEntry {
        id: Some("login-focused".into()),
        bounds: Some(PixelRect::new(0, 0, 390, 320)),
        extensions: Some(extensions),
        ..Default::default()
    }]);

    open_golden::write_file("login_focus.png", &doc, false)?;
    Ok(())
}''',
          'dotnet': '''using System.Collections.Generic;
using System.Text.Json.Nodes;
using OpenGolden;
using OpenGoldenApi = OpenGolden.OpenGolden;

var doc = new OpenGoldenDocument
{
    SceneType = SceneType.Golden,
    Goldens =
    [
        new ImageEntry
        {
            Id = "login-focused",
            Bounds = new PixelRect(0, 0, 390, 320),
            Extensions = new Dictionary<string, JsonNode?>
            {
                ["com.example.focus"] = new JsonObject
                {
                    ["activeId"] = "email-input",
                    ["nodes"] = new JsonArray(
                        new JsonObject
                        {
                            ["id"] = "email-input",
                            ["order"] = 1,
                            ["hasFocus"] = true,
                            ["bounds"] = new PixelRect(24, 72, 342, 48).ToJsonObject(),
                        },
                        new JsonObject
                        {
                            ["id"] = "password-input",
                            ["order"] = 2,
                            ["hasFocus"] = false,
                            ["bounds"] = new PixelRect(24, 136, 342, 48).ToJsonObject(),
                        },
                        new JsonObject
                        {
                            ["id"] = "submit-button",
                            ["order"] = 3,
                            ["hasFocus"] = false,
                            ["bounds"] = new PixelRect(24, 208, 342, 52).ToJsonObject(),
                        }
                    ),
                },
            },
        },
    ],
};

OpenGoldenApi.WriteFile("login_focus.png", doc);''',
        },
      ),
    ],
  ),
];

List<DocsGoal> get allDocsGoals => [
  for (final group in docsGoalGroups) ...group.goals,
];
