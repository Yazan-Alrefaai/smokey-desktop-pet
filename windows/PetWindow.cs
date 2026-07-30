using System.Diagnostics;
using System.Windows;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Threading;

namespace SmokeyPet;

internal enum PetMode
{
    Idle,
    Sleeping,
    Walking,
    SeekingWindow,
    WindowClimbUp,
    WindowTop,
    WindowClimbDown,
    ScreenClimbUp,
    Ceiling,
    ScreenClimbDown,
    Held,
    Falling
}

internal sealed class PetWindow : Window, IDisposable
{
    private const double BaselineY = PetRenderer.PetCenterY + PetRenderer.PawOffset;
    private const double Gravity = 1_250;

    private static readonly string[] FriendlyThoughts =
    {
        "Hi!",
        "Mrrp?",
        "I'm exploring.",
        "Nice window!",
        "Tiny break?",
        "You're doing great.",
        "What are we making?",
        "I found an edge!"
    };

    private readonly Random random = new();
    private readonly PetRenderer renderer = new();
    private readonly DispatcherTimer timer;
    private readonly Stopwatch clock = Stopwatch.StartNew();

    private HwndSource? source;
    private nint handle;
    private TrayController? tray;
    private PetMode mode = PetMode.Idle;

    private double lastFrameTime;
    private double time;
    private double speed;
    private double targetSpeed;
    private double facing = 1;
    private double angle;
    private double stepPhase;
    private double moodTimer = 1.2;
    private double speedMultiplier = 1;

    private double blinkTimer = 2.4;
    private double blinkRemaining;
    private double earTimer = 3.3;
    private double earRemaining;
    private double tailAngle;
    private double tailVelocity;
    private double squash = 1;
    private double surprise;
    private double hopOffset;
    private double hopVelocity;

    private string speech = "";
    private double speechAge;
    private double speechRemaining;
    private double greetingDelay = 0.9;
    private double randomSpeechTimer = 20;
    private double cursorGreetingCooldown;
    private bool wokeForCursor;

    private bool dragging;
    private bool dragStarted;
    private NativeMethods.PointI pressPoint;
    private Point dragOffset;
    private double fallVelocity;
    private double fallLandingTop;
    private NativeMethods.WindowSurface? fallLandingSurface;

    private NativeMethods.WindowSurface? adventure;
    private bool adventureStartsLeft;
    private bool screenWallIsLeft;
    private bool clickThrough;

    internal bool IsPaused { get; private set; }
    internal bool ExploreWindows { get; private set; } = true;
    internal string SpeedName { get; private set; } = "Normal";

    internal PetWindow()
    {
        Title = "Smokey Pet";
        Width = PetRenderer.ViewSize;
        Height = PetRenderer.ViewSize;
        Content = renderer;
        AllowsTransparency = true;
        Background = Brushes.Transparent;
        WindowStyle = WindowStyle.None;
        ResizeMode = ResizeMode.NoResize;
        ShowInTaskbar = false;
        Topmost = true;
        Focusable = false;
        ShowActivated = false;
        UseLayoutRounding = false;

        timer = new DispatcherTimer(DispatcherPriority.Render)
        {
            Interval = TimeSpan.FromMilliseconds(33)
        };
        timer.Tick += OnFrame;

        SourceInitialized += OnSourceInitialized;
        Loaded += OnLoaded;
        Closed += (_, _) => timer.Stop();

        renderer.MouseLeftButtonDown += OnPetMouseDown;
        renderer.MouseMove += OnPetMouseMove;
        renderer.MouseLeftButtonUp += OnPetMouseUp;
        renderer.MouseRightButtonDown += OnPetRightMouseDown;
    }

    internal void AttachTray(TrayController trayController)
    {
        tray = trayController;
    }

    private void OnSourceInitialized(object? sender, EventArgs e)
    {
        handle = new WindowInteropHelper(this).Handle;
        source = HwndSource.FromHwnd(handle);
        source?.AddHook(WindowProcedure);

        var style = NativeMethods.GetWindowLongPtr(handle, NativeMethods.GwlExStyle).ToInt64();
        style |= NativeMethods.WsExToolWindow | NativeMethods.WsExNoActivate;
        NativeMethods.SetWindowLongPtr(handle, NativeMethods.GwlExStyle, new nint(style));
    }

    private void OnLoaded(object sender, RoutedEventArgs e)
    {
        var work = SystemParameters.WorkArea;
        Left = work.Left + (work.Width - Width) / 2;
        Top = FloorTop(work);
        timer.Start();
    }

    private void OnFrame(object? sender, EventArgs e)
    {
        var now = clock.Elapsed.TotalSeconds;
        var dt = lastFrameTime <= 0 ? 1.0 / 30.0 : Math.Min(1.0 / 12.0, now - lastFrameTime);
        lastFrameTime = now;
        time += dt;

        UpdateSpeech(dt);
        UpdateCursorAwareness(dt);
        UpdateSmallAnimations(dt);
        UpdateHop(dt);

        if (!IsPaused && mode != PetMode.Held)
        {
            UpdateBehavior(dt);
        }
        else if (IsPaused)
        {
            speed = Approach(speed, 0, 110 * dt);
        }

        UpdateRenderer();
        UpdateClickThrough();
        renderer.InvalidateVisual();
    }

    private void UpdateBehavior(double dt)
    {
        var work = SystemParameters.WorkArea;
        var movingForGait = speed;

        switch (mode)
        {
            case PetMode.Idle:
                speed = Approach(speed, 0, 100 * dt);
                moodTimer -= dt;
                if (moodTimer <= 0)
                {
                    PickNewFloorMood(work);
                }
                break;

            case PetMode.Sleeping:
                speed = Approach(speed, 0, 100 * dt);
                moodTimer -= dt;
                if (moodTimer <= 0)
                {
                    mode = PetMode.Idle;
                    moodTimer = random.NextDouble() * 1.5 + 0.7;
                }
                break;

            case PetMode.Walking:
                speed = Approach(speed, targetSpeed, 85 * dt);
                Left += speed * dt;
                CheckFloorEdges(work);
                moodTimer -= dt;
                if (moodTimer <= 0)
                {
                    mode = PetMode.Idle;
                    targetSpeed = 0;
                    moodTimer = random.NextDouble() * 3.0 + 1.5;
                }
                break;

            case PetMode.SeekingWindow:
                if (!RefreshAdventure(work))
                {
                    ReturnToFloorWalk(work);
                    break;
                }

                var desiredEdge = adventureStartsLeft
                    ? adventure!.Bounds.Left + PetRenderer.PawOffset
                    : adventure!.Bounds.Right - PetRenderer.PawOffset;
                var currentCenter = Left + PetRenderer.PetCenterX;
                var direction = Math.Sign(desiredEdge - currentCenter);
                targetSpeed = direction * 48 * speedMultiplier;
                speed = Approach(speed, targetSpeed, 110 * dt);
                Left += speed * dt;
                if (Math.Abs((Left + PetRenderer.PetCenterX) - desiredEdge) <= 4 ||
                    Math.Sign(desiredEdge - (Left + PetRenderer.PetCenterX)) != direction)
                {
                    mode = PetMode.WindowClimbUp;
                    ApplyWindowWallPose(goingUp: true);
                    speed = 48 * speedMultiplier;
                    targetSpeed = speed;
                    ShowSpeech("Up I go!", 1.7);
                }
                break;

            case PetMode.WindowClimbUp:
                if (!RefreshAdventure(work))
                {
                    BeginFalling();
                    break;
                }

                movingForGait = 48 * speedMultiplier;
                ApplyWindowWallPose(goingUp: true);
                Top -= 52 * speedMultiplier * dt;
                var windowTop = adventure!.Bounds.Top - BaselineY;
                if (Top <= windowTop)
                {
                    Top = windowTop;
                    angle = 0;
                    mode = PetMode.WindowTop;
                    facing = adventureStartsLeft ? 1 : -1;
                    speed = facing * 34 * speedMultiplier;
                    targetSpeed = speed;
                    var inset = 42.0;
                    Left = (adventureStartsLeft
                        ? adventure.Bounds.Left + inset
                        : adventure.Bounds.Right - inset) - PetRenderer.PetCenterX;
                    moodTimer = random.NextDouble() * 3 + 3;
                }
                break;

            case PetMode.WindowTop:
                if (!RefreshAdventure(work))
                {
                    BeginFalling();
                    break;
                }

                Top = adventure!.Bounds.Top - BaselineY;
                targetSpeed = facing * 34 * speedMultiplier;
                speed = Approach(speed, targetSpeed, 90 * dt);
                Left += speed * dt;
                moodTimer -= dt;

                var petCenter = Left + PetRenderer.PetCenterX;
                var reachedFarEdge = facing > 0
                    ? petCenter >= adventure.Bounds.Right - 38
                    : petCenter <= adventure.Bounds.Left + 38;
                if (reachedFarEdge || moodTimer <= 0)
                {
                    adventureStartsLeft = facing < 0;
                    mode = PetMode.WindowClimbDown;
                    ApplyWindowWallPose(goingUp: false);
                    ShowSpeech("Coming down.", 1.6);
                }
                break;

            case PetMode.WindowClimbDown:
                movingForGait = 48 * speedMultiplier;
                if (adventure is not null)
                {
                    RefreshAdventure(work);
                }
                ApplyWindowWallPose(goingUp: false);
                Top += 55 * speedMultiplier * dt;
                if (Top >= FloorTop(work))
                {
                    Top = FloorTop(work);
                    angle = 0;
                    adventure = null;
                    mode = PetMode.Idle;
                    speed = 0;
                    targetSpeed = 0;
                    facing = random.Next(2) == 0 ? -1 : 1;
                    moodTimer = random.NextDouble() * 2 + 0.7;
                    ShowSpeech("Made it!", 1.5);
                }
                break;

            case PetMode.ScreenClimbUp:
                movingForGait = 52 * speedMultiplier;
                ApplyScreenWallPose(work, goingUp: true);
                Top -= 55 * speedMultiplier * dt;
                if (Top <= CeilingTop(work))
                {
                    Top = CeilingTop(work);
                    mode = PetMode.Ceiling;
                    angle = 180;
                    facing = screenWallIsLeft ? -1 : 1;
                    speed = (screenWallIsLeft ? 1 : -1) * 42 * speedMultiplier;
                    targetSpeed = speed;
                    ShowSpeech("New route!", 1.7);
                }
                break;

            case PetMode.Ceiling:
                angle = 180;
                targetSpeed = (screenWallIsLeft ? 1 : -1) * 42 * speedMultiplier;
                speed = Approach(speed, targetSpeed, 85 * dt);
                Left += speed * dt;
                var destinationWall = screenWallIsLeft ? work.Right : work.Left;
                var centerAtCeiling = Left + PetRenderer.PetCenterX;
                var atDestination = screenWallIsLeft
                    ? centerAtCeiling >= destinationWall
                    : centerAtCeiling <= destinationWall;
                if (atDestination)
                {
                    screenWallIsLeft = !screenWallIsLeft;
                    mode = PetMode.ScreenClimbDown;
                    ApplyScreenWallPose(work, goingUp: false);
                    speed = 50 * speedMultiplier;
                    targetSpeed = speed;
                }
                break;

            case PetMode.ScreenClimbDown:
                movingForGait = 52 * speedMultiplier;
                ApplyScreenWallPose(work, goingUp: false);
                Top += 58 * speedMultiplier * dt;
                if (Top >= FloorTop(work))
                {
                    Top = FloorTop(work);
                    angle = 0;
                    mode = PetMode.Idle;
                    facing = screenWallIsLeft ? 1 : -1;
                    speed = 0;
                    targetSpeed = 0;
                    moodTimer = random.NextDouble() * 2 + 0.8;
                    ShowSpeech("Hi again!", 1.7);
                }
                break;

            case PetMode.Falling:
                fallVelocity += Gravity * dt;
                Top += fallVelocity * dt;
                movingForGait = 0;
                if (Top >= fallLandingTop)
                {
                    Top = fallLandingTop;
                    squash = 1 - Math.Min(0.28, fallVelocity / 2_600);
                    surprise = 1;
                    fallVelocity = 0;
                    angle = 0;

                    if (fallLandingSurface is not null &&
                        NativeMethods.TryGetWindowBounds(fallLandingSurface.Handle, out var landedBounds))
                    {
                        adventure = fallLandingSurface with { Bounds = landedBounds };
                        mode = PetMode.WindowTop;
                        facing = random.Next(2) == 0 ? -1 : 1;
                        speed = facing * 28 * speedMultiplier;
                        targetSpeed = speed;
                        moodTimer = random.NextDouble() * 3 + 2;
                        ShowSpeech("Soft landing.", 1.6);
                    }
                    else
                    {
                        adventure = null;
                        mode = PetMode.Idle;
                        speed = 0;
                        targetSpeed = 0;
                        moodTimer = random.NextDouble() + 0.5;
                    }
                    fallLandingSurface = null;
                }
                break;
        }

        if (Math.Abs(movingForGait) > 2)
        {
            stepPhase += Math.Abs(movingForGait) * dt * 0.11;
        }
    }

    private void PickNewFloorMood(Rect work)
    {
        if (ExploreWindows && random.NextDouble() < 0.26 && TryBeginWindowAdventure(work))
        {
            return;
        }

        if (random.NextDouble() < 0.15)
        {
            mode = PetMode.Sleeping;
            targetSpeed = 0;
            moodTimer = random.NextDouble() * 5 + 4;
            return;
        }

        mode = PetMode.Walking;
        var pace = (random.NextDouble() * 21 + 25) * speedMultiplier;
        var center = Left + PetRenderer.PetCenterX;
        var margin = 130.0;
        if (center < work.Left + margin)
        {
            targetSpeed = pace;
        }
        else if (center > work.Right - margin)
        {
            targetSpeed = -pace;
        }
        else
        {
            targetSpeed = random.Next(2) == 0 ? -pace : pace;
        }
        facing = Math.Sign(targetSpeed);
        moodTimer = random.NextDouble() * 5 + 3;
    }

    private bool TryBeginWindowAdventure(Rect work)
    {
        var currentX = Left + PetRenderer.PetCenterX;
        var surfaces = NativeMethods.GetUsefulWindowSurfaces(handle, work)
            .Where(surface =>
                surface.Bounds.Top > work.Top + 110 &&
                surface.Bounds.Top < work.Bottom - 230 &&
                surface.Bounds.Bottom >= work.Bottom - 90 &&
                surface.Bounds.Left > work.Left - 30 &&
                surface.Bounds.Right < work.Right + 30)
            .Select(surface =>
            {
                var leftDistance = Math.Abs(currentX - surface.Bounds.Left);
                var rightDistance = Math.Abs(currentX - surface.Bounds.Right);
                return new
                {
                    Surface = surface,
                    StartsLeft = leftDistance <= rightDistance,
                    Distance = Math.Min(leftDistance, rightDistance)
                };
            })
            .OrderBy(item => item.Distance)
            .Take(4)
            .ToArray();

        if (surfaces.Length == 0)
        {
            return false;
        }

        var chosen = surfaces[random.Next(surfaces.Length)];
        adventure = chosen.Surface;
        adventureStartsLeft = chosen.StartsLeft;
        mode = PetMode.SeekingWindow;
        moodTimer = 20;
        ShowSpeech("Let's explore!", 1.8);
        return true;
    }

    private bool RefreshAdventure(Rect work)
    {
        if (adventure is null ||
            !NativeMethods.TryGetWindowBounds(adventure.Handle, out var bounds) ||
            bounds.Width < 280 ||
            bounds.Height < 160 ||
            !bounds.IntersectsWith(work))
        {
            adventure = null;
            return false;
        }

        adventure = adventure with { Bounds = bounds };
        return true;
    }

    private void CheckFloorEdges(Rect work)
    {
        var center = Left + PetRenderer.PetCenterX;
        var movingLeft = speed < 0;
        var hitEdge = movingLeft ? center <= work.Left : center >= work.Right;
        if (!hitEdge)
        {
            return;
        }

        var leftEdge = movingLeft;
        if (random.NextDouble() < 0.68)
        {
            BeginScreenClimb(leftEdge);
        }
        else
        {
            speed = leftEdge ? Math.Abs(speed) : -Math.Abs(speed);
            targetSpeed = speed;
            facing = Math.Sign(speed);
        }
    }

    private void BeginScreenClimb(bool leftWall)
    {
        screenWallIsLeft = leftWall;
        mode = PetMode.ScreenClimbUp;
        ApplyScreenWallPose(SystemParameters.WorkArea, goingUp: true);
        speed = 50 * speedMultiplier;
        targetSpeed = speed;
        ShowSpeech(random.Next(2) == 0 ? "Climb time!" : "Going up!", 1.7);
    }

    private void ReturnToFloorWalk(Rect work)
    {
        adventure = null;
        angle = 0;
        Top = Math.Min(Top, FloorTop(work));
        if (Top < FloorTop(work) - 2)
        {
            BeginFalling();
            return;
        }

        mode = PetMode.Walking;
        targetSpeed = (random.Next(2) == 0 ? -1 : 1) * 35 * speedMultiplier;
        facing = Math.Sign(targetSpeed);
        moodTimer = random.NextDouble() * 3 + 2;
    }

    private void ApplyWindowWallPose(bool goingUp)
    {
        if (adventure is null)
        {
            return;
        }

        var edge = adventureStartsLeft
            ? adventure.Bounds.Left
            : adventure.Bounds.Right;
        ApplyWallPose(edge, adventureStartsLeft, goingUp);
    }

    private void ApplyScreenWallPose(Rect work, bool goingUp)
    {
        ApplyWallPose(
            screenWallIsLeft ? work.Left : work.Right,
            screenWallIsLeft,
            goingUp);
    }

    private void ApplyWallPose(double edge, bool leftWall, bool goingUp)
    {
        if (leftWall)
        {
            angle = 90;
            facing = goingUp ? -1 : 1;
            Left = edge + PetRenderer.PawOffset - PetRenderer.PetCenterX;
        }
        else
        {
            angle = -90;
            facing = goingUp ? 1 : -1;
            Left = edge - PetRenderer.PawOffset - PetRenderer.PetCenterX;
        }
    }

    private void UpdateCursorAwareness(double dt)
    {
        cursorGreetingCooldown = Math.Max(0, cursorGreetingCooldown - dt);
        if (!NativeMethods.GetCursorPos(out var cursor))
        {
            return;
        }

        var petX = Left + PetRenderer.PetCenterX;
        var petY = Top + PetRenderer.PetCenterY;
        var dx = cursor.X - petX;
        var dy = cursor.Y - petY;
        var distance = Math.Sqrt(dx * dx + dy * dy);
        renderer.State.LookX = Math.Clamp(dx / 85, -1, 1);

        if (distance < 60)
        {
            surprise = Math.Max(surprise, 0.7);
            if (mode == PetMode.Sleeping && !wokeForCursor)
            {
                wokeForCursor = true;
                mode = PetMode.Idle;
                moodTimer = 1;
                ShowSpeech("Oh! Hi.", 1.8);
            }
        }
        else if (distance > 150)
        {
            wokeForCursor = false;
        }

        if (distance < 150 &&
            cursorGreetingCooldown <= 0 &&
            speechRemaining <= 0 &&
            mode is PetMode.Idle or PetMode.Walking)
        {
            ShowSpeech(random.Next(2) == 0 ? "Hi!" : "Hello there!", 2);
            cursorGreetingCooldown = 32;
        }
    }

    private void UpdateSmallAnimations(double dt)
    {
        blinkTimer -= dt;
        if (blinkTimer <= 0 && blinkRemaining <= 0)
        {
            blinkRemaining = 0.18;
            blinkTimer = random.NextDouble() * 3.8 + 2.2;
        }

        if (blinkRemaining > 0)
        {
            blinkRemaining = Math.Max(0, blinkRemaining - dt);
            var progress = (0.18 - blinkRemaining) / 0.18;
            renderer.State.Blink = Math.Sin(progress * Math.PI);
        }
        else
        {
            renderer.State.Blink = 0;
        }

        earTimer -= dt;
        if (earTimer <= 0 && earRemaining <= 0)
        {
            earRemaining = 0.24;
            earTimer = random.NextDouble() * 4.5 + 2.5;
        }

        if (earRemaining > 0)
        {
            earRemaining = Math.Max(0, earRemaining - dt);
            var progress = (0.24 - earRemaining) / 0.24;
            renderer.State.EarTwitch = Math.Sin(progress * Math.PI * 2);
        }
        else
        {
            renderer.State.EarTwitch = 0;
        }

        var tailDrive =
            -speed * 0.005 +
            Math.Sin(time * 1.3) * 0.10 +
            Math.Sin(stepPhase) * 0.04;
        tailVelocity += ((tailDrive - tailAngle) * 68 - tailVelocity * 7.3) * dt;
        tailAngle += tailVelocity * dt;

        squash += (1 - squash) * Math.Min(1, dt * 12);
        surprise = Math.Max(0, surprise - dt * 1.9);
    }

    private void UpdateHop(double dt)
    {
        if (hopOffset >= 0 && hopVelocity >= 0)
        {
            hopOffset = 0;
            hopVelocity = 0;
            return;
        }

        hopVelocity += 620 * dt;
        hopOffset += hopVelocity * dt;
        if (hopOffset > 0)
        {
            hopOffset = 0;
            hopVelocity = 0;
            squash = 0.88;
        }
    }

    private void UpdateSpeech(double dt)
    {
        if (greetingDelay > 0)
        {
            greetingDelay -= dt;
            if (greetingDelay <= 0)
            {
                ShowSpeech("Hi! I'm Smokey.", 2.8);
                cursorGreetingCooldown = 12;
            }
        }

        randomSpeechTimer -= dt;
        if (randomSpeechTimer <= 0)
        {
            if (speechRemaining <= 0 && mode is PetMode.Idle or PetMode.Walking or PetMode.WindowTop)
            {
                ShowSpeech(FriendlyThoughts[random.Next(FriendlyThoughts.Length)], 2.3);
            }
            randomSpeechTimer = random.NextDouble() * 35 + 28;
        }

        if (speechRemaining > 0)
        {
            speechAge += dt;
            speechRemaining = Math.Max(0, speechRemaining - dt);
        }
        else
        {
            speech = "";
            speechAge = 0;
        }
    }

    private void UpdateRenderer()
    {
        renderer.State.Time = time;
        renderer.State.StepPhase = stepPhase;
        renderer.State.Speed = speed;
        renderer.State.Facing = facing == 0 ? 1 : facing;
        renderer.State.Angle = angle;
        renderer.State.TailAngle = tailAngle;
        renderer.State.Squash = squash;
        renderer.State.HopOffset = hopOffset;
        renderer.State.Surprise = surprise;
        renderer.State.Held = mode == PetMode.Held;
        renderer.State.Sleeping = mode == PetMode.Sleeping;
        renderer.State.HasFloorShadow =
            mode is PetMode.Idle or PetMode.Sleeping or PetMode.Walking or PetMode.SeekingWindow or PetMode.WindowTop;
        renderer.State.Speech = speech;
        renderer.State.SpeechOpacity = speechRemaining <= 0
            ? 0
            : Math.Min(1, Math.Min(speechAge / 0.16, speechRemaining / 0.38));
    }

    private void ShowSpeech(string message, double seconds)
    {
        speech = message;
        speechAge = 0;
        speechRemaining = seconds;
    }

    private void OnPetMouseDown(object sender, MouseButtonEventArgs e)
    {
        if (!NativeMethods.GetCursorPos(out pressPoint))
        {
            return;
        }

        dragging = true;
        dragStarted = false;
        dragOffset = new Point(pressPoint.X - Left, pressPoint.Y - Top);
        surprise = 1;
        squash = 0.88;
        renderer.CaptureMouse();
        e.Handled = true;
    }

    private void OnPetMouseMove(object sender, MouseEventArgs e)
    {
        if (!dragging || e.LeftButton != MouseButtonState.Pressed ||
            !NativeMethods.GetCursorPos(out var cursor))
        {
            return;
        }

        if (!dragStarted)
        {
            var distance = Math.Sqrt(
                Math.Pow(cursor.X - pressPoint.X, 2) +
                Math.Pow(cursor.Y - pressPoint.Y, 2));
            if (distance < 4)
            {
                return;
            }

            dragStarted = true;
            mode = PetMode.Held;
            angle = 0;
            speed = 0;
            targetSpeed = 0;
            adventure = null;
            SetClickThrough(false);
            ShowSpeech("Wheee!", 1.4);
        }

        Left = cursor.X - dragOffset.X;
        Top = cursor.Y - dragOffset.Y;
        e.Handled = true;
    }

    private void OnPetMouseUp(object sender, MouseButtonEventArgs e)
    {
        if (!dragging)
        {
            return;
        }

        renderer.ReleaseMouseCapture();
        dragging = false;

        if (dragStarted)
        {
            dragStarted = false;
            BeginFalling();
        }
        else
        {
            hopOffset = -1;
            hopVelocity = -195;
            surprise = 1;
            ShowSpeech(random.Next(2) == 0 ? "Mrrp!" : "Boop!", 1.35);
        }

        e.Handled = true;
    }

    private void OnPetRightMouseDown(object sender, MouseButtonEventArgs e)
    {
        tray?.ShowMenu();
        e.Handled = true;
    }

    private void BeginFalling()
    {
        mode = PetMode.Falling;
        angle = 0;
        facing = facing == 0 ? 1 : facing;
        speed = 0;
        targetSpeed = 0;
        fallVelocity = 0;
        FindLanding();
    }

    private void FindLanding()
    {
        var work = SystemParameters.WorkArea;
        var currentPawY = Top + BaselineY;
        var petX = Left + PetRenderer.PetCenterX;
        var floorSurfaceY = work.Bottom;
        fallLandingSurface = null;

        if (ExploreWindows)
        {
            foreach (var surface in NativeMethods.GetUsefulWindowSurfaces(handle, work))
            {
                var r = surface.Bounds;
                if (petX > r.Left + 24 &&
                    petX < r.Right - 24 &&
                    r.Top >= currentPawY - 2 &&
                    r.Top < floorSurfaceY)
                {
                    floorSurfaceY = r.Top;
                    fallLandingSurface = surface;
                }
            }
        }

        fallLandingTop = floorSurfaceY - BaselineY;
        if (Top >= fallLandingTop)
        {
            Top = fallLandingTop - 1;
        }
    }

    private void UpdateClickThrough()
    {
        if (!NativeMethods.GetCursorPos(out var cursor))
        {
            return;
        }

        var shouldPassThrough = !dragging && !IsPointOverPet(cursor.X, cursor.Y);
        SetClickThrough(shouldPassThrough);
    }

    private void SetClickThrough(bool enabled)
    {
        if (handle == 0 || clickThrough == enabled)
        {
            return;
        }

        var style = NativeMethods.GetWindowLongPtr(handle, NativeMethods.GwlExStyle).ToInt64();
        if (enabled)
        {
            style |= NativeMethods.WsExTransparent;
        }
        else
        {
            style &= ~NativeMethods.WsExTransparent;
        }
        NativeMethods.SetWindowLongPtr(handle, NativeMethods.GwlExStyle, new nint(style));
        clickThrough = enabled;
    }

    private bool IsPointOverPet(double screenX, double screenY)
    {
        var x = screenX - Left - PetRenderer.PetCenterX;
        var y = screenY - Top - PetRenderer.PetCenterY - hopOffset;

        var radians = -angle * Math.PI / 180;
        var rotatedX = x * Math.Cos(radians) - y * Math.Sin(radians);
        var rotatedY = x * Math.Sin(radians) + y * Math.Cos(radians);
        rotatedX *= facing == 0 ? 1 : facing;

        var body = Math.Pow((rotatedX + 4) / 77, 2) + Math.Pow((rotatedY + 5) / 54, 2) <= 1;
        var head = Math.Pow((rotatedX - 48) / 31, 2) + Math.Pow((rotatedY + 23) / 32, 2) <= 1;
        var tail = rotatedX is >= -82 and <= -38 && rotatedY is >= -65 and <= 18;
        return body || head || tail;
    }

    private nint WindowProcedure(
        nint hwnd,
        int message,
        nint wParam,
        nint lParam,
        ref bool handled)
    {
        if (message == NativeMethods.WmMouseActivate)
        {
            handled = true;
            return NativeMethods.MaNoActivate;
        }

        if (message == NativeMethods.WmNcHitTest)
        {
            var raw = lParam.ToInt64();
            var x = (short)(raw & 0xffff);
            var y = (short)((raw >> 16) & 0xffff);
            if (!IsPointOverPet(x, y))
            {
                handled = true;
                return NativeMethods.HtTransparent;
            }
        }

        return 0;
    }

    internal void SayHello()
    {
        surprise = 1;
        hopOffset = -1;
        hopVelocity = -175;
        ShowSpeech("Hi! Good to see you.", 2.6);
    }

    internal void ComeHere()
    {
        var work = SystemParameters.WorkArea;
        if (NativeMethods.GetCursorPos(out var cursor))
        {
            Left = Math.Clamp(
                cursor.X - PetRenderer.PetCenterX,
                work.Left - PetRenderer.PetCenterX,
                work.Right - PetRenderer.PetCenterX);
        }

        Top = FloorTop(work);
        mode = PetMode.Idle;
        angle = 0;
        speed = 0;
        targetSpeed = 0;
        adventure = null;
        moodTimer = 1.5;
        ShowSpeech("Here I am!", 2);
    }

    internal void TogglePaused()
    {
        IsPaused = !IsPaused;
        if (IsPaused)
        {
            ShowSpeech("Nap mode.", 1.8);
        }
        else
        {
            moodTimer = Math.Min(moodTimer, 1);
            ShowSpeech("Let's go!", 1.8);
        }
    }

    internal void ToggleExploreWindows()
    {
        ExploreWindows = !ExploreWindows;
        ShowSpeech(
            ExploreWindows ? "Window adventures on!" : "I'll stay on screen edges.",
            2.4);
    }

    internal void SetSpeed(string name)
    {
        SpeedName = name;
        speedMultiplier = name switch
        {
            "Calm" => 0.72,
            "Playful" => 1.38,
            _ => 1
        };
        ShowSpeech(name == "Playful" ? "Zoom!" : name == "Calm" ? "Easy does it." : "Nice pace.", 1.7);
    }

    internal void Quit()
    {
        System.Windows.Application.Current.Shutdown();
    }

    private static double FloorTop(Rect work) => work.Bottom - BaselineY;

    private static double CeilingTop(Rect work) =>
        work.Top - (PetRenderer.PetCenterY - PetRenderer.PawOffset);

    private static double Approach(double value, double target, double amount)
    {
        if (value < target)
        {
            return Math.Min(target, value + amount);
        }
        if (value > target)
        {
            return Math.Max(target, value - amount);
        }
        return value;
    }

    public void Dispose()
    {
        timer.Stop();
        if (source is not null)
        {
            source.RemoveHook(WindowProcedure);
            source = null;
        }
    }
}
