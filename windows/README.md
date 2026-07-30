# Smokey Pet for Windows

This folder contains the native Windows WPF version of Smokey.

## Run for development

```powershell
dotnet run --project .\SmokeyPet.csproj
```

## Publish

```powershell
dotnet publish .\SmokeyPet.csproj -c Release -r win-x64 `
  --self-contained true -p:PublishSingleFile=true
```

The published executable is under:

```text
bin\Release\net8.0-windows\win-x64\publish\SmokeyPet.exe
```

Smokey uses a transparent always-on-top window, native top-level window
discovery, a system-tray menu, and procedural WPF vector drawing. He makes no
network requests.
