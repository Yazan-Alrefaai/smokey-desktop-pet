using System.Globalization;
using System.Windows;
using System.Windows.Media;

namespace SmokeyPet;

internal sealed class PetVisualState
{
    internal double Time { get; set; }
    internal double StepPhase { get; set; }
    internal double Speed { get; set; }
    internal double Facing { get; set; } = 1;
    internal double Angle { get; set; }
    internal double Blink { get; set; }
    internal double EarTwitch { get; set; }
    internal double TailAngle { get; set; }
    internal double Squash { get; set; } = 1;
    internal double HopOffset { get; set; }
    internal double Surprise { get; set; }
    internal double LookX { get; set; }
    internal bool Held { get; set; }
    internal bool Sleeping { get; set; }
    internal bool HasFloorShadow { get; set; } = true;
    internal string Speech { get; set; } = "";
    internal double SpeechOpacity { get; set; }
}

internal sealed class PetRenderer : FrameworkElement
{
    internal const double ViewSize = 220;
    internal const double PetCenterX = 110;
    internal const double PetCenterY = 130;
    internal const double PawOffset = 45;

    private static readonly Color Grey = Color.FromRgb(112, 116, 130);
    private static readonly Color GreyDark = Color.FromRgb(73, 77, 91);
    private static readonly Color GreyLight = Color.FromRgb(160, 165, 177);
    private static readonly Color WhiteFur = Color.FromRgb(246, 244, 239);
    private static readonly Color WhiteShade = Color.FromRgb(221, 218, 211);
    private static readonly Color EyeGold = Color.FromRgb(174, 183, 95);
    private static readonly Color EyeDeep = Color.FromRgb(118, 132, 52);

    private static readonly SolidColorBrush GreyBrush = Frozen(new SolidColorBrush(Grey));
    private static readonly SolidColorBrush GreyDarkBrush = Frozen(new SolidColorBrush(GreyDark));
    private static readonly SolidColorBrush GreyLightBrush = Frozen(new SolidColorBrush(GreyLight));
    private static readonly SolidColorBrush WhiteBrush = Frozen(new SolidColorBrush(WhiteFur));
    private static readonly SolidColorBrush WhiteShadeBrush = Frozen(new SolidColorBrush(WhiteShade));
    private static readonly SolidColorBrush PinkBrush =
        Frozen(new SolidColorBrush(Color.FromRgb(229, 157, 164)));
    private static readonly SolidColorBrush EarPinkBrush =
        Frozen(new SolidColorBrush(Color.FromRgb(208, 148, 155)));
    private static readonly SolidColorBrush InkBrush =
        Frozen(new SolidColorBrush(Color.FromRgb(35, 32, 33)));
    private static readonly SolidColorBrush BubbleBrush =
        Frozen(new SolidColorBrush(Color.FromArgb(244, 255, 255, 252)));
    private static readonly SolidColorBrush BubbleTextBrush =
        Frozen(new SolidColorBrush(Color.FromRgb(52, 55, 65)));

    private static readonly LinearGradientBrush BodyBrush = Frozen(
        new LinearGradientBrush(
            new GradientStopCollection
            {
                new(GreyLight, 0),
                new(Grey, 0.52),
                new(GreyDark, 1)
            },
            new Point(0, 0),
            new Point(0, 1)));

    private static readonly LinearGradientBrush HeadBrush = Frozen(
        new LinearGradientBrush(
            new GradientStopCollection
            {
                new(GreyLight, 0),
                new(Grey, 1)
            },
            new Point(0, 0),
            new Point(0, 1)));

    private static readonly LinearGradientBrush EyeBrush = Frozen(
        new LinearGradientBrush(
            new GradientStopCollection
            {
                new(EyeGold, 0),
                new(EyeDeep, 1)
            },
            new Point(0, 0),
            new Point(0, 1)));

    private static readonly Pen SoftOutline =
        Frozen(new Pen(new SolidColorBrush(Color.FromArgb(88, 53, 55, 67)), 0.8));
    private static readonly Pen WhiskerPen =
        Frozen(new Pen(new SolidColorBrush(Color.FromArgb(220, 255, 255, 255)), 1.05)
        {
            StartLineCap = PenLineCap.Round,
            EndLineCap = PenLineCap.Round
        });

    private static readonly Geometry BodyGeometry = Frozen(Geometry.Parse(
        "M -51,8 C -52,-9 -42,-25 -26,-28 " +
        "C -10,-31 2,-24 14,-27 C 29,-29 41,-18 43,-4 " +
        "C 47,11 34,26 16,28 C -5,31 -39,28 -51,8 Z"));

    private static readonly Geometry ChestGeometry = Frozen(Geometry.Parse(
        "M 21,-21 C 36,-18 43,-6 39,10 C 36,24 24,29 10,27 " +
        "C 20,18 17,7 17,-2 C 17,-10 17,-16 21,-21 Z"));

    internal PetVisualState State { get; } = new();

    internal PetRenderer()
    {
        Width = ViewSize;
        Height = ViewSize;
        SnapsToDevicePixels = false;
        Focusable = false;
    }

    protected override void OnRender(DrawingContext dc)
    {
        base.OnRender(dc);
        DrawSpeech(dc);
        DrawFloorShadow(dc);

        var walking = Math.Abs(State.Speed) > 3;
        var bob = walking
            ? Math.Abs(Math.Sin(State.StepPhase)) * 2.4
            : Math.Sin(State.Time * 1.45) * 0.7;

        dc.PushTransform(new TranslateTransform(
            PetCenterX,
            PetCenterY + bob + State.HopOffset));
        dc.PushTransform(new RotateTransform(State.Angle));
        dc.PushTransform(new ScaleTransform(State.Facing, 1));
        dc.PushTransform(new ScaleTransform(
            1 / Math.Max(0.72, State.Squash),
            Math.Max(0.72, State.Squash),
            0,
            PawOffset));

        DrawTail(dc);
        DrawLegs(dc, far: true, walking);
        DrawBody(dc);
        DrawLegs(dc, far: false, walking);
        DrawHead(dc);

        dc.Pop();
        dc.Pop();
        dc.Pop();
        dc.Pop();

        if (State.Sleeping)
        {
            DrawSleepMarks(dc);
        }
    }

    private void DrawSpeech(DrawingContext dc)
    {
        if (State.SpeechOpacity <= 0.01 || string.IsNullOrWhiteSpace(State.Speech))
        {
            return;
        }

        var text = new FormattedText(
            State.Speech,
            CultureInfo.CurrentCulture,
            FlowDirection.LeftToRight,
            new Typeface(new FontFamily("Segoe UI"), FontStyles.Normal, FontWeights.SemiBold, FontStretches.Normal),
            14,
            BubbleTextBrush,
            VisualTreeHelper.GetDpi(this).PixelsPerDip);

        var width = Math.Min(198, Math.Max(62, text.Width + 28));
        if (text.Width > width - 22)
        {
            text.MaxTextWidth = width - 22;
            text.MaxLineCount = 2;
            text.Trimming = TextTrimming.CharacterEllipsis;
        }

        var height = Math.Max(38, text.Height + 18);
        var x = (ViewSize - width) / 2;
        const double y = 8;
        var opacity = Math.Clamp(State.SpeechOpacity, 0, 1);

        dc.PushOpacity(opacity);
        dc.DrawRoundedRectangle(
            new SolidColorBrush(Color.FromArgb(45, 0, 0, 0)),
            null,
            new Rect(x + 2, y + 3, width, height),
            13,
            13);
        dc.DrawRoundedRectangle(
            BubbleBrush,
            new Pen(new SolidColorBrush(Color.FromArgb(52, 63, 66, 78)), 1),
            new Rect(x, y, width, height),
            13,
            13);

        var tail = new StreamGeometry();
        using (var ctx = tail.Open())
        {
            ctx.BeginFigure(new Point(95, y + height - 1), true, true);
            ctx.LineTo(new Point(110, y + height + 11), true, false);
            ctx.LineTo(new Point(119, y + height - 1), true, false);
        }
        tail.Freeze();
        dc.DrawGeometry(BubbleBrush, null, tail);
        dc.DrawText(text, new Point(x + 14, y + 8));
        dc.Pop();
    }

    private void DrawFloorShadow(DrawingContext dc)
    {
        if (!State.HasFloorShadow || Math.Abs(State.Angle) > 1)
        {
            return;
        }

        var shadow = new RadialGradientBrush(
            Color.FromArgb(72, 28, 29, 35),
            Color.FromArgb(0, 28, 29, 35));
        dc.DrawEllipse(
            shadow,
            null,
            new Point(PetCenterX - 2, PetCenterY + PawOffset + 2),
            57,
            9);
    }

    private void DrawTail(DrawingContext dc)
    {
        dc.PushTransform(new RotateTransform(State.TailAngle * 32, -42, -5));

        var tail = new StreamGeometry();
        using (var ctx = tail.Open())
        {
            ctx.BeginFigure(new Point(-42, -3), false, false);
            ctx.BezierTo(
                new Point(-62, -7),
                new Point(-75, -36),
                new Point(-58, -55),
                true,
                false);
        }
        tail.Freeze();

        var tailPen = new Pen(GreyBrush, 13)
        {
            StartLineCap = PenLineCap.Round,
            EndLineCap = PenLineCap.Round,
            LineJoin = PenLineJoin.Round
        };
        dc.DrawGeometry(null, tailPen, tail);

        var highlight = new StreamGeometry();
        using (var ctx = highlight.Open())
        {
            ctx.BeginFigure(new Point(-65, -34), false, false);
            ctx.BezierTo(
                new Point(-69, -43),
                new Point(-64, -52),
                new Point(-57, -55),
                true,
                false);
        }
        highlight.Freeze();
        dc.DrawGeometry(
            null,
            new Pen(WhiteBrush, 12)
            {
                StartLineCap = PenLineCap.Round,
                EndLineCap = PenLineCap.Round
            },
            highlight);
        dc.Pop();
    }

    private void DrawLegs(DrawingContext dc, bool far, bool walking)
    {
        var phaseOffset = far ? Math.PI : 0;
        var alpha = far ? 0.68 : 1.0;
        var legs = far
            ? new[] { (-28.0, true), (12.0, false) }
            : new[] { (-18.0, true), (27.0, false) };

        dc.PushOpacity(alpha);
        for (var i = 0; i < legs.Length; i++)
        {
            double movement;
            if (State.Held)
            {
                movement = Math.Sin(State.Time * 5.5 + phaseOffset + i * Math.PI) * 0.7;
            }
            else
            {
                movement = walking
                    ? Math.Sin(State.StepPhase + phaseOffset + (i == 0 ? Math.PI : 0))
                    : 0;
            }

            var swing = movement * 5.2;
            var rise = Math.Max(0, movement) * 4.2;
            var x = legs[i].Item1 + swing;
            var y = 17 + rise;
            var isHind = legs[i].Item2;
            var legBrush = isHind ? GreyBrush : WhiteBrush;

            dc.DrawRoundedRectangle(
                legBrush,
                isHind ? null : new Pen(WhiteShadeBrush, 0.8),
                new Rect(x - 4.2, y, 8.4, PawOffset - y),
                4.2,
                4.2);
            dc.DrawEllipse(
                WhiteBrush,
                new Pen(WhiteShadeBrush, 0.8),
                new Point(x + 1.1, PawOffset),
                6.5,
                4.2);
        }
        dc.Pop();
    }

    private static void DrawBody(DrawingContext dc)
    {
        dc.DrawGeometry(BodyBrush, SoftOutline, BodyGeometry);
        dc.DrawGeometry(WhiteBrush, null, ChestGeometry);

        var bellyWash = new RadialGradientBrush(
            Color.FromArgb(238, 247, 245, 240),
            Color.FromArgb(0, 247, 245, 240));
        dc.DrawEllipse(bellyWash, null, new Point(11, 15), 29, 17);

        var haunch = new RadialGradientBrush(
            Color.FromArgb(76, 58, 60, 72),
            Color.FromArgb(0, 58, 60, 72));
        dc.DrawEllipse(haunch, null, new Point(-31, 4), 19, 20);
    }

    private void DrawHead(DrawingContext dc)
    {
        DrawEar(dc, new Point(37, -40), -17 + State.EarTwitch * 12);
        DrawEar(dc, new Point(57, -41), 15 - State.EarTwitch * 10);

        dc.DrawEllipse(WhiteBrush, null, new Point(38, -8), 18, 17);
        dc.DrawEllipse(HeadBrush, SoftOutline, new Point(47, -23), 24, 22);

        var muzzle = Geometry.Parse(
            "M 34,-17 C 35,-8 40,-2 48,-4 C 54,-2 64,-8 64,-16 " +
            "C 60,-13 55,-14 49,-15 C 43,-13 38,-13 34,-17 Z");
        dc.DrawGeometry(WhiteBrush, null, muzzle);

        var blaze = Geometry.Parse(
            "M 43,-44 C 47,-39 51,-36 51,-29 C 51,-24 48,-20 45,-18 " +
            "C 42,-25 39,-30 40,-36 C 40,-39 41,-42 43,-44 Z");
        dc.DrawGeometry(WhiteBrush, null, blaze);

        DrawEyes(dc);
        DrawMuzzle(dc);
    }

    private static void DrawEar(DrawingContext dc, Point center, double angle)
    {
        dc.PushTransform(new RotateTransform(angle, center.X, center.Y));

        var outer = new StreamGeometry();
        using (var ctx = outer.Open())
        {
            ctx.BeginFigure(new Point(center.X - 9, center.Y + 6), true, true);
            ctx.LineTo(new Point(center.X, center.Y - 16), true, false);
            ctx.LineTo(new Point(center.X + 9, center.Y + 6), true, false);
        }
        outer.Freeze();
        dc.DrawGeometry(GreyBrush, SoftOutline, outer);

        var inner = new StreamGeometry();
        using (var ctx = inner.Open())
        {
            ctx.BeginFigure(new Point(center.X - 5, center.Y + 3), true, true);
            ctx.LineTo(new Point(center.X, center.Y - 10), true, false);
            ctx.LineTo(new Point(center.X + 5, center.Y + 3), true, false);
        }
        inner.Freeze();
        dc.DrawGeometry(EarPinkBrush, null, inner);
        dc.Pop();
    }

    private void DrawEyes(DrawingContext dc)
    {
        var open = Math.Clamp(1 - State.Blink, 0.05, 1);
        var grow = 1 + State.Surprise * 0.22;

        foreach (var data in new[] { (40.0, 0.93), (55.0, 1.0) })
        {
            var cx = data.Item1 + State.LookX * 1.5;
            const double cy = -25;

            if (open < 0.17)
            {
                var closed = new StreamGeometry();
                using var ctx = closed.Open();
                ctx.BeginFigure(new Point(cx - 4, cy), false, false);
                ctx.BezierTo(
                    new Point(cx - 2, cy + 2.8),
                    new Point(cx + 2, cy + 2.8),
                    new Point(cx + 4, cy),
                    true,
                    false);
                dc.DrawGeometry(
                    null,
                    new Pen(InkBrush, 1.6)
                    {
                        StartLineCap = PenLineCap.Round,
                        EndLineCap = PenLineCap.Round
                    },
                    closed);
                continue;
            }

            var eyeRect = new Rect(
                cx - 4.4 * data.Item2 * grow,
                cy - 5.2 * open * grow,
                8.8 * data.Item2 * grow,
                10.4 * open * grow);
            dc.DrawEllipse(
                EyeBrush,
                new Pen(GreyDarkBrush, 0.8),
                new Point(cx, cy),
                eyeRect.Width / 2,
                eyeRect.Height / 2);
            dc.DrawEllipse(
                InkBrush,
                null,
                new Point(cx + State.LookX * 0.5, cy),
                1.55,
                Math.Max(2.2, eyeRect.Height / 2));
            dc.DrawEllipse(
                Brushes.White,
                null,
                new Point(cx + 1.8, cy - eyeRect.Height * 0.22),
                1.15,
                1.15);
        }
    }

    private static void DrawMuzzle(DrawingContext dc)
    {
        var nose = new StreamGeometry();
        using (var ctx = nose.Open())
        {
            ctx.BeginFigure(new Point(48, -16), true, true);
            ctx.LineTo(new Point(55, -16), true, false);
            ctx.BezierTo(
                new Point(54, -12),
                new Point(50, -12),
                new Point(48, -16),
                true,
                false);
        }
        nose.Freeze();
        dc.DrawGeometry(PinkBrush, null, nose);

        var mouthPen = new Pen(GreyDarkBrush, 1.15)
        {
            StartLineCap = PenLineCap.Round,
            EndLineCap = PenLineCap.Round
        };
        var mouth = new StreamGeometry();
        using (var ctx = mouth.Open())
        {
            ctx.BeginFigure(new Point(51.5, -13), false, false);
            ctx.LineTo(new Point(51.5, -10), true, false);
            ctx.BezierTo(
                new Point(49, -7),
                new Point(46, -8),
                new Point(45, -9),
                true,
                false);
            ctx.BeginFigure(new Point(51.5, -10), false, false);
            ctx.BezierTo(
                new Point(54, -7),
                new Point(57, -8),
                new Point(58, -9),
                true,
                false);
        }
        mouth.Freeze();
        dc.DrawGeometry(null, mouthPen, mouth);

        foreach (var y in new[] { -15.0, -11.5, -8.0 })
        {
            var whisker = new StreamGeometry();
            using var ctx = whisker.Open();
            ctx.BeginFigure(new Point(57, y), false, false);
            ctx.BezierTo(
                new Point(63, y - 1),
                new Point(69, y - 1),
                new Point(75, y + 1),
                true,
                false);
            dc.DrawGeometry(null, WhiskerPen, whisker);
        }
    }

    private void DrawSleepMarks(DrawingContext dc)
    {
        var alpha = 0.45 + Math.Sin(State.Time * 2) * 0.25;
        dc.PushOpacity(alpha);
        var z = new FormattedText(
            "z  z",
            CultureInfo.InvariantCulture,
            FlowDirection.LeftToRight,
            new Typeface("Segoe UI Semibold"),
            16,
            BubbleTextBrush,
            VisualTreeHelper.GetDpi(this).PixelsPerDip);
        dc.DrawText(z, new Point(154, 65));
        dc.Pop();
    }

    private static T Frozen<T>(T freezable) where T : Freezable
    {
        freezable.Freeze();
        return freezable;
    }
}
