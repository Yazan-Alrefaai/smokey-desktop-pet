using System.Threading;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace SmokeyPet;

internal static class Program
{
    [STAThread]
    private static void Main(string[] args)
    {
        if (args.Length == 2 && args[0].Equals("--render-preview", StringComparison.OrdinalIgnoreCase))
        {
            RenderPreview(args[1]);
            return;
        }

        using var onePetOnly = new Mutex(true, @"Local\SmokeyPet.Windows.V2", out var isFirstPet);
        if (!isFirstPet)
        {
            MessageBox.Show(
                "Smokey is already exploring your desktop.",
                "Smokey Pet",
                MessageBoxButton.OK,
                MessageBoxImage.Information);
            return;
        }

        var app = new Application
        {
            ShutdownMode = ShutdownMode.OnExplicitShutdown
        };

        var pet = new PetWindow();
        using var tray = new TrayController(pet);
        pet.AttachTray(tray);
        app.Exit += (_, _) => pet.Dispose();
        pet.Show();
        app.Run();
    }

    private static void RenderPreview(string outputPath)
    {
        _ = new Application();
        var pet = new PetRenderer();
        pet.State.Time = 1.2;
        pet.State.StepPhase = 0.8;
        pet.State.Speed = 32;
        pet.State.Facing = 1;
        pet.State.TailAngle = 0.12;
        pet.State.LookX = 0.35;
        pet.State.Speech = "Hi! I'm Smokey.";
        pet.State.SpeechOpacity = 1;

        pet.Measure(new Size(PetRenderer.ViewSize, PetRenderer.ViewSize));
        pet.Arrange(new Rect(0, 0, PetRenderer.ViewSize, PetRenderer.ViewSize));
        pet.UpdateLayout();

        var bitmap = new RenderTargetBitmap(
            (int)PetRenderer.ViewSize * 2,
            (int)PetRenderer.ViewSize * 2,
            192,
            192,
            PixelFormats.Pbgra32);
        bitmap.Render(pet);

        var encoder = new PngBitmapEncoder();
        encoder.Frames.Add(BitmapFrame.Create(bitmap));
        using var stream = System.IO.File.Create(outputPath);
        encoder.Save(stream);
    }
}
