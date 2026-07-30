using System.Runtime.InteropServices;
using System.Text;
using System.Windows;

namespace SmokeyPet;

internal static class NativeMethods
{
    internal const int GwlExStyle = -20;
    internal const long WsExTransparent = 0x00000020L;
    internal const long WsExToolWindow = 0x00000080L;
    internal const long WsExNoActivate = 0x08000000L;

    internal const int WmNcHitTest = 0x0084;
    internal const int WmMouseActivate = 0x0021;
    internal const int HtTransparent = -1;
    internal const int MaNoActivate = 3;

    private const int DwmwaCloaked = 14;

    [StructLayout(LayoutKind.Sequential)]
    internal struct PointI
    {
        internal int X;
        internal int Y;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct RectI
    {
        internal int Left;
        internal int Top;
        internal int Right;
        internal int Bottom;
    }

    internal sealed record WindowSurface(nint Handle, Rect Bounds, string Title);

    private delegate bool EnumWindowsProc(nint hWnd, nint lParam);

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool GetCursorPos(out PointI point);

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool EnumWindows(EnumWindowsProc callback, nint lParam);

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool IsWindowVisible(nint hWnd);

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool IsIconic(nint hWnd);

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GetWindowRect(nint hWnd, out RectI rect);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetWindowTextLength(nint hWnd);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetWindowText(nint hWnd, StringBuilder text, int maxCount);

    [DllImport("dwmapi.dll")]
    private static extern int DwmGetWindowAttribute(
        nint hWnd,
        int attribute,
        out int value,
        int valueSize);

    [DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW")]
    internal static extern nint GetWindowLongPtr(nint hWnd, int index);

    [DllImport("user32.dll", EntryPoint = "SetWindowLongPtrW")]
    internal static extern nint SetWindowLongPtr(nint hWnd, int index, nint value);

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool DestroyIcon(nint icon);

    internal static bool TryGetWindowBounds(nint handle, out Rect bounds)
    {
        bounds = Rect.Empty;
        if (handle == 0 || !IsWindowVisible(handle) || IsIconic(handle) ||
            !GetWindowRect(handle, out var native))
        {
            return false;
        }

        bounds = new Rect(
            native.Left,
            native.Top,
            Math.Max(0, native.Right - native.Left),
            Math.Max(0, native.Bottom - native.Top));
        return bounds.Width > 0 && bounds.Height > 0;
    }

    internal static IReadOnlyList<WindowSurface> GetUsefulWindowSurfaces(
        nint excludedHandle,
        Rect workArea)
    {
        var result = new List<WindowSurface>();

        EnumWindows((handle, _) =>
        {
            if (handle == excludedHandle || !IsWindowVisible(handle) || IsIconic(handle))
            {
                return true;
            }

            if (DwmGetWindowAttribute(
                    handle,
                    DwmwaCloaked,
                    out var cloaked,
                    sizeof(int)) == 0 && cloaked != 0)
            {
                return true;
            }

            var titleLength = GetWindowTextLength(handle);
            if (titleLength <= 0 || !GetWindowRect(handle, out var r))
            {
                return true;
            }

            var width = r.Right - r.Left;
            var height = r.Bottom - r.Top;
            if (width < 300 || height < 180)
            {
                return true;
            }

            var bounds = new Rect(r.Left, r.Top, width, height);
            if (!bounds.IntersectsWith(workArea))
            {
                return true;
            }

            var text = new StringBuilder(Math.Min(titleLength + 1, 260));
            GetWindowText(handle, text, text.Capacity);
            if (text.Length == 0)
            {
                return true;
            }

            result.Add(new WindowSurface(handle, bounds, text.ToString()));
            return true;
        }, 0);

        return result;
    }
}
