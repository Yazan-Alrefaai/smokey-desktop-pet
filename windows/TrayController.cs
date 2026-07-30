using Microsoft.Win32;
using Drawing = System.Drawing;
using Forms = System.Windows.Forms;

namespace SmokeyPet;

internal sealed class TrayController : IDisposable
{
    private const string RunKeyPath = @"Software\Microsoft\Windows\CurrentVersion\Run";
    private const string RunValueName = "SmokeyPet";

    private readonly PetWindow pet;
    private readonly Forms.NotifyIcon notifyIcon;
    private readonly Forms.ContextMenuStrip menu;
    private readonly Drawing.Icon icon;
    private readonly Forms.ToolStripMenuItem pauseItem;
    private readonly Forms.ToolStripMenuItem exploreItem;
    private readonly Forms.ToolStripMenuItem startupItem;
    private readonly Dictionary<string, Forms.ToolStripMenuItem> speedItems = new();

    internal TrayController(PetWindow petWindow)
    {
        pet = petWindow;
        icon = CreateCatIcon();
        menu = new Forms.ContextMenuStrip
        {
            ShowImageMargin = false,
            Font = new Drawing.Font("Segoe UI", 9.5f)
        };

        menu.Items.Add(Item("Say hello", (_, _) => pet.SayHello()));
        menu.Items.Add(Item("Come here", (_, _) => pet.ComeHere()));
        menu.Items.Add(new Forms.ToolStripSeparator());

        exploreItem = Item("Explore app windows", (_, _) =>
        {
            pet.ToggleExploreWindows();
            RefreshChecks();
        });
        exploreItem.CheckOnClick = false;
        menu.Items.Add(exploreItem);

        pauseItem = Item("Pause roaming", (_, _) =>
        {
            pet.TogglePaused();
            RefreshChecks();
        });
        pauseItem.CheckOnClick = false;
        menu.Items.Add(pauseItem);

        var speedMenu = new Forms.ToolStripMenuItem("Movement speed");
        foreach (var speed in new[] { "Calm", "Normal", "Playful" })
        {
            var captured = speed;
            var entry = Item(speed, (_, _) =>
            {
                pet.SetSpeed(captured);
                RefreshChecks();
            });
            speedItems[speed] = entry;
            speedMenu.DropDownItems.Add(entry);
        }
        menu.Items.Add(speedMenu);
        menu.Items.Add(new Forms.ToolStripSeparator());

        startupItem = Item("Start Smokey with Windows", (_, _) =>
        {
            SetStartWithWindows(!IsStartWithWindowsEnabled());
            RefreshChecks();
        });
        menu.Items.Add(startupItem);

        menu.Items.Add(Item("About Smokey", (_, _) =>
        {
            System.Windows.MessageBox.Show(
                "Smokey Pet 2.0 for Windows\n\n" +
                "A friendly offline desktop cat. Smokey walks, naps, watches the pointer, " +
                "talks, climbs screen edges, and explores suitable app-window borders.\n\n" +
                "No network, account, API, or subscription is used.",
                "About Smokey",
                System.Windows.MessageBoxButton.OK,
                System.Windows.MessageBoxImage.Information);
        }));
        menu.Items.Add(new Forms.ToolStripSeparator());
        menu.Items.Add(Item("Quit Smokey", (_, _) => pet.Quit()));

        notifyIcon = new Forms.NotifyIcon
        {
            Icon = icon,
            Text = "Smokey Pet",
            Visible = true,
            ContextMenuStrip = menu
        };
        notifyIcon.DoubleClick += (_, _) => pet.ComeHere();
        menu.Opening += (_, _) => RefreshChecks();
        RefreshChecks();
    }

    internal void ShowMenu()
    {
        RefreshChecks();
        menu.Show(Forms.Cursor.Position);
    }

    private static Forms.ToolStripMenuItem Item(string text, EventHandler onClick)
    {
        var item = new Forms.ToolStripMenuItem(text);
        item.Click += onClick;
        return item;
    }

    private void RefreshChecks()
    {
        pauseItem.Checked = pet.IsPaused;
        exploreItem.Checked = pet.ExploreWindows;
        startupItem.Checked = IsStartWithWindowsEnabled();

        foreach (var pair in speedItems)
        {
            pair.Value.Checked = pair.Key == pet.SpeedName;
        }
    }

    private static bool IsStartWithWindowsEnabled()
    {
        using var key = Registry.CurrentUser.OpenSubKey(RunKeyPath, writable: false);
        return key?.GetValue(RunValueName) is string value && !string.IsNullOrWhiteSpace(value);
    }

    private static void SetStartWithWindows(bool enabled)
    {
        try
        {
            using var key = Registry.CurrentUser.CreateSubKey(RunKeyPath, writable: true);
            if (enabled)
            {
                var executable = Environment.ProcessPath
                    ?? throw new InvalidOperationException("The application path is unavailable.");
                key.SetValue(RunValueName, $"\"{executable}\"");
            }
            else
            {
                key.DeleteValue(RunValueName, throwOnMissingValue: false);
            }
        }
        catch (Exception ex)
        {
            System.Windows.MessageBox.Show(
                $"Windows could not update the startup setting.\n\n{ex.Message}",
                "Smokey Pet",
                System.Windows.MessageBoxButton.OK,
                System.Windows.MessageBoxImage.Warning);
        }
    }

    private static Drawing.Icon CreateCatIcon()
    {
        using var bitmap = new Drawing.Bitmap(64, 64, Drawing.Imaging.PixelFormat.Format32bppArgb);
        using (var graphics = Drawing.Graphics.FromImage(bitmap))
        {
            graphics.SmoothingMode = Drawing.Drawing2D.SmoothingMode.AntiAlias;
            graphics.Clear(Drawing.Color.Transparent);

            using var grey = new Drawing.SolidBrush(Drawing.Color.FromArgb(255, 112, 116, 130));
            using var white = new Drawing.SolidBrush(Drawing.Color.FromArgb(255, 246, 244, 239));
            using var pink = new Drawing.SolidBrush(Drawing.Color.FromArgb(255, 225, 151, 159));
            using var gold = new Drawing.SolidBrush(Drawing.Color.FromArgb(255, 174, 183, 95));
            using var ink = new Drawing.SolidBrush(Drawing.Color.FromArgb(255, 35, 32, 33));

            graphics.FillPolygon(grey, new[]
            {
                new Drawing.PointF(11, 24),
                new Drawing.PointF(17, 4),
                new Drawing.PointF(29, 18)
            });
            graphics.FillPolygon(grey, new[]
            {
                new Drawing.PointF(36, 17),
                new Drawing.PointF(49, 4),
                new Drawing.PointF(54, 25)
            });
            graphics.FillEllipse(grey, 8, 13, 48, 46);
            graphics.FillEllipse(white, 18, 30, 35, 27);
            graphics.FillPolygon(white, new[]
            {
                new Drawing.PointF(27, 13),
                new Drawing.PointF(37, 13),
                new Drawing.PointF(35, 38),
                new Drawing.PointF(26, 37)
            });
            graphics.FillEllipse(gold, 19, 25, 10, 13);
            graphics.FillEllipse(gold, 37, 25, 10, 13);
            graphics.FillEllipse(ink, 23, 25, 3, 13);
            graphics.FillEllipse(ink, 41, 25, 3, 13);
            graphics.FillPolygon(pink, new[]
            {
                new Drawing.PointF(29, 40),
                new Drawing.PointF(37, 40),
                new Drawing.PointF(33, 45)
            });
        }

        var iconHandle = bitmap.GetHicon();
        try
        {
            using var borrowed = Drawing.Icon.FromHandle(iconHandle);
            return (Drawing.Icon)borrowed.Clone();
        }
        finally
        {
            NativeMethods.DestroyIcon(iconHandle);
        }
    }

    public void Dispose()
    {
        notifyIcon.Visible = false;
        notifyIcon.Dispose();
        menu.Dispose();
        icon.Dispose();
    }
}
