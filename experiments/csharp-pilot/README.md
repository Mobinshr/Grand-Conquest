# Grand Conquest — C# integration pilot

This folder is an isolated Godot 4.7.2 .NET project. It verifies that a GDScript node can call a C# node and receive deterministic results.

## What it tests

- GDScript calls the public C# method `CalculateSupply`.
- C# returns the correct remaining supply.
- Supply never drops below zero.
- The pilot runs headlessly in GitHub Actions.

## Run locally

Install the Godot 4.7.2 .NET editor and the .NET 8 SDK, then run:

```sh
dotnet build CSharpPilot.sln --configuration Debug
godot --headless --path . --editor --build-solutions --quit
godot --headless --path . --quit-after 10
```

The expected output includes:

```text
C# bridge passed: GDScript successfully called C# supply calculations.
```

## Important

This is a proof of interoperability only. It does not modify the main game's scripts, project settings, APK export preset, signing setup, release version, or existing Android build workflow.

Godot's C# support on Android is currently documented as experimental. The existing GDScript Android APK remains the production build until a separate Android .NET export and device test are completed.
