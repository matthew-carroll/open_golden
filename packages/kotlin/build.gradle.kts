import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    kotlin("jvm") version "2.1.20"
    id("com.vanniktech.maven.publish") version "0.35.0"
}

group = "org.opengolden"
version = "0.1.0"

repositories {
    mavenCentral()
}

dependencies {
    testImplementation(kotlin("test"))
    testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}

kotlin {
    jvmToolchain(21)
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
        allWarningsAsErrors.set(true)
    }
}

tasks.withType<JavaCompile>().configureEach {
    sourceCompatibility = JavaVersion.VERSION_17.toString()
    targetCompatibility = JavaVersion.VERSION_17.toString()
    options.release.set(17)
}

tasks.test {
    useJUnitPlatform()
}

mavenPublishing {
    publishToMavenCentral(automaticRelease = true, validateDeployment = true)
    signAllPublications()

    coordinates(group.toString(), "open-golden", version.toString())

    pom {
        name.set("OpenGolden")
        description.set(
            "Cross-platform PNG metadata protocol for golden and snapshot testing. " +
                "Losslessly reads, writes, strips, and validates OpenGolden iTXt chunks " +
                "with zero runtime dependencies.",
        )
        inceptionYear.set("2026")
        url.set("https://opengolden.org")

        licenses {
            license {
                name.set("MIT License")
                url.set("https://opensource.org/licenses/MIT")
                distribution.set("repo")
            }
            license {
                name.set("The Apache License, Version 2.0")
                url.set("https://www.apache.org/licenses/LICENSE-2.0.txt")
                distribution.set("repo")
            }
        }

        developers {
            developer {
                id.set("opengolden")
                name.set("OpenGolden Contributors")
                url.set("https://opengolden.org")
            }
        }

        scm {
            url.set("https://github.com/matthew-carroll/open_golden")
            connection.set("scm:git:git://github.com/matthew-carroll/open_golden.git")
            developerConnection.set("scm:git:ssh://git@github.com/matthew-carroll/open_golden.git")
        }
    }
}
