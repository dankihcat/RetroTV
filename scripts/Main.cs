using System;
using System.Collections.Generic;
using System.Linq;
using AnalogTvAddon;
using Godot;
using Env = Godot.Environment;

namespace RetroTV;

// The room: the TV model with the signal chain's picture on its screen, an orbiting camera and the mixer panel.
public partial class Main : Node3D
{
	static readonly Dictionary<string, string> Names = new()
	{
		["snow"] = "Snow", ["sat"] = "Colour loss", ["ghost"] = "Ghosting", ["vroll"] = "V-hold", ["hsync"] = "H-sync loss",
		["intf"] = "Interference", ["chroma"] = "Chroma shift", ["inv"] = "Inversion", ["sharp"] = "Sharpness",
		["tune"] = "Fine tuning", ["enc"] = "Encoding",
	};
	// The effects that are switches, and their check box texts.
	static readonly Dictionary<string, string> Switches = new() { ["inv"] = "Negative" };

	AnalogTv _tv;
	AnalogTvAudio _audio;
	VideoStreamPlayer _video;
	TestCard _card;
	ShaderMaterial _screen;
	Camera3D _cam;
	Control _panel;
	Button _pause;
	OptionButton _sourcePicker;
	CheckBox _scopeOn;
	HSlider _scopeLine;
	Label _scopeLineText, _scopeCaption;
	Control _scopeView;
	readonly Dictionary<string, Action<double>> _set = new();  // effect id -> sets its control, in percent
	readonly List<string> _sources = new();

	const int PanelWidth = 340;
	Vector3 _target, _front;
	float _yaw, _pitch = .08f, _dist, _minDist, _maxDist;

	int _frames;
	ulong _benchStart;
	int _shotFrame = 90;
	string _shot;

	public override void _Ready()
	{
		BuildRoom();
		_tv = new AnalogTv();
		AddChild(_tv.Node);
		BuildSource();
		_audio = new AnalogTvAudio(_tv);
		AddChild(_audio.Node);
		_audio.Route(_video);
		BuildTv();
		BuildPanel();
		UpdateCamera();
		GetViewport().SizeChanged += UpdateCamera;
		ApplyArgs();
	}

	void BuildRoom()
	{
		var env = new Env
		{
			BackgroundMode = Env.BGMode.Color,
			BackgroundColor = new Color(.035f, .032f, .03f),
			AmbientLightSource = Env.AmbientSource.Color,
			AmbientLightColor = new Color(.55f, .5f, .45f),
			AmbientLightEnergy = .6f,
			TonemapMode = Env.ToneMapper.Linear,
		};
		AddChild(new WorldEnvironment { Environment = env });
		var lamp = new DirectionalLight3D { LightEnergy = .55f, LightColor = new Color(1, .93f, .82f), ShadowEnabled = true };
		AddChild(lamp);
		lamp.RotationDegrees = new Vector3(-40, 150, 0);
		_cam = new Camera3D { Fov = 40, Current = true };
		AddChild(_cam);
	}

	// What goes into the chain: the test card, or a video letterboxed into 360×270 on the source's dark grey.
	void BuildSource()
	{
		var vp = _tv.SourceViewport;
		_card = new TestCard();
		vp.AddChild(_card);
		_video = new VideoStreamPlayer { Expand = true, Loop = true, Visible = false };
		vp.AddChild(_video);
		_sources.Add("Test card");
		_sources.AddRange(DirAccess.GetFilesAt("res://videos")
			.Select(f => f.Replace(".import", "").Replace(".remap", ""))
			.Where(f => f.EndsWith(".ogv")).Distinct().OrderBy(f => f));
	}

	void SelectSource(int i)
	{
		_video.Stop();
		_video.Visible = i > 0;
		_card.Visible = i == 0;
		if (i == 0) return;
		_video.Stream = GD.Load<VideoStream>("res://videos/" + _sources[i]);
		_video.Play();
		_video.Paused = !_tv.Playing;
	}

	void BuildTv()
	{
		var tv = GD.Load<PackedScene>("res://models/grandmas_tv.glb").Instantiate<Node3D>();
		AddChild(tv);
		var meshes = tv.FindChildren("*", "MeshInstance3D", true, false).Cast<MeshInstance3D>().ToList();
		// The model carries one plane per screen state (noise, no signal, two channels, empty); only the empty one is
		// kept, and the chain's picture goes on it.
		var screen = meshes.First(m => m.Name.ToString().StartsWith("TV_screenempty"));
		foreach (var m in meshes.Where(m => m.Name.ToString().StartsWith("TV_screen") && m != screen)) m.Visible = false;
		var glass = meshes.First(m => m.Name.ToString().StartsWith("TV_glass"));
		var body = meshes.First(m => m.Name.ToString().StartsWith("TV_Tv"));

		Aabb local = screen.GetAabb();
		Aabb world = screen.GlobalTransform * local;
		_target = world.GetCenter();
		_front = (glass.GlobalTransform * glass.GetAabb()).GetCenter() - _target;
		_front.Y = 0;
		_front = _front.LengthSquared() > 1e-8f ? _front.Normalized() : Vector3.Back;
		_yaw = 0;

		// Map the picture so it reads left to right and top to bottom as seen from the front.
		Basis b = screen.GlobalBasis;
		Vector3 right = (-_front).Cross(Vector3.Up);
		float width = local.Size.X * b.X.Length(), height = local.Size.Z * b.Z.Length();
		_screen = new ShaderMaterial { Shader = GD.Load<Shader>("res://addons/analog_tv/shaders/crt_screen.gdshader") };
		_screen.SetShaderParameter("picture", _tv.Output);
		_screen.SetShaderParameter("uv_source", 1);
		_screen.SetShaderParameter("x_range", new Vector2(local.Position.X, local.End.X));
		_screen.SetShaderParameter("z_range", new Vector2(local.Position.Z, local.End.Z));
		_screen.SetShaderParameter("screen_aspect", width / height);
		_screen.SetShaderParameter("flip_x", b.X.Dot(right) < 0);
		_screen.SetShaderParameter("flip_y", b.Z.Dot(Vector3.Up) < 0);
		screen.MaterialOverride = _screen;

		float tvHeight = (body.GlobalTransform * body.GetAabb()).Size.Y;
		_dist = tvHeight * 2.2f;
		_minDist = height * 1.1f;
		_maxDist = tvHeight * 6;
		UpdateCamera();
	}

	void UpdateCamera()
	{
		var dir = _front.Rotated(Vector3.Up, _yaw);
		dir = dir.Rotated(dir.Cross(Vector3.Up).Normalized(), -_pitch);
		_cam.Position = _target + dir * _dist;
		_cam.LookAt(_target, Vector3.Up);
		_cam.Near = Math.Max(.001f, _dist * .01f);
		_cam.Far = _dist * 100;
		// Keep the TV in the middle of the space left of the panel.
		var win = GetViewport().GetVisibleRect().Size;
		float visibleWidth = 2 * _dist * Mathf.Tan(Mathf.DegToRad(_cam.Fov / 2)) * win.X / win.Y;
		_cam.HOffset = _panel is { Visible: true } ? visibleWidth * _panel.Size.X / 2 / win.X : 0;
		LayoutScope();
	}

	void BuildPanel()
	{
		var layer = new CanvasLayer();
		AddChild(layer);
		var panel = new PanelContainer { CustomMinimumSize = new Vector2(PanelWidth, 0), GrowHorizontal = Control.GrowDirection.Begin };
		panel.SetAnchorsPreset(Control.LayoutPreset.RightWide);
		panel.OffsetLeft = -PanelWidth;
		layer.AddChild(panel);
		_panel = panel;
		var margin = new MarginContainer();
		foreach (var side in new[] { "left", "right", "top", "bottom" }) margin.AddThemeConstantOverride("margin_" + side, 14);
		panel.AddChild(margin);
		var box = new VBoxContainer();
		box.AddThemeConstantOverride("separation", 8);
		margin.AddChild(box);

		var title = new Label { Text = "Analog TV Signal Mixer" };
		title.AddThemeFontSizeOverride("font_size", 22);
		box.AddChild(title);
		box.AddChild(new Label { Text = "Watch TV like you are in 1998", Modulate = new Color(1, 1, 1, .6f) });

		var source = new OptionButton { ClipText = true, CustomMinimumSize = new Vector2(60, 0) };
		foreach (var s in _sources) source.AddItem(s);
		source.ItemSelected += i => SelectSource((int)i);
		box.AddChild(Row("Source", source));
		_sourcePicker = source;

		var buttons = new HBoxContainer();
		_pause = new Button { Text = "Pause" };
		_pause.Pressed += TogglePause;
		var clean = new Button { Text = "Clean signal", ToggleMode = true };
		clean.Toggled += on =>
		{
			_screen.SetShaderParameter("picture", on ? _tv.Source : _tv.Output);
			_audio.Clean = on;
		};
		buttons.AddChild(_pause);
		buttons.AddChild(clean);
		box.AddChild(buttons);
		box.AddChild(new HSeparator());

		foreach (var id in AnalogTv.Ids)
		{
			if (Switches.TryGetValue(id, out var text))
			{
				var check = new CheckBox { Text = text };
				check.Toggled += on => _tv[id] = on ? 1 : 0;
				check.ButtonPressed = AnalogTv.Defaults[id] >= 0.5;
				_set[id] = x => check.ButtonPressed = x >= 50;
				box.AddChild(Row(Names[id], check));
				continue;
			}
			if (id == "enc")
			{
				var pick = new OptionButton { ClipText = true, CustomMinimumSize = new Vector2(60, 0) };
				foreach (var e in AnalogTv.Encodings) pick.AddItem(e);
				pick.ItemSelected += i => _tv[id] = i;
				_set[id] = x =>
				{
					pick.Select((int)Math.Clamp(Math.Round(x), 0, AnalogTv.Encodings.Length - 1));
					_tv[id] = pick.Selected;
				};
				box.AddChild(Row(Names[id], pick));
				continue;
			}
			var slider = new HSlider { MinValue = 0, MaxValue = 100, Step = 1, SizeFlagsHorizontal = Control.SizeFlags.ExpandFill };
			var value = new Label { CustomMinimumSize = new Vector2(44, 0), HorizontalAlignment = HorizontalAlignment.Right };
			slider.ValueChanged += x =>
			{
				_tv[id] = (float)x / 100;
				value.Text = x + "%";
			};
			slider.Value = Math.Round(AnalogTv.Defaults[id] * 100);
			value.Text = slider.Value + "%";
			_set[id] = x => slider.Value = x;
			box.AddChild(Row(Names[id], slider, value));
		}
		var reset = new Button { Text = "All to defaults" };
		reset.Pressed += () =>
		{
			foreach (var id in AnalogTv.Ids) _set[id](Math.Round(AnalogTv.Defaults[id] * 100));
		};
		box.AddChild(reset);
		box.AddChild(new HSeparator());

		// Waveform monitor: one picture line, marked across the screen, drawn at the bottom as a scope shows it.
		_scopeOn = new CheckBox();
		_scopeLine = new HSlider { MinValue = 1, MaxValue = AnalogTv.Height, Step = 1, Value = AnalogTv.Height / 2, SizeFlagsHorizontal = Control.SizeFlags.ExpandFill };
		_scopeLineText = new Label { CustomMinimumSize = new Vector2(44, 0), HorizontalAlignment = HorizontalAlignment.Right };
		_scopeOn.Toggled += _ => UpdateScope();
		_scopeLine.ValueChanged += _ => UpdateScope();
		box.AddChild(Row("Scope line", _scopeOn, _scopeLine, _scopeLineText));
		var view = new TextureRect
		{
			Texture = _tv.Scope,
			ExpandMode = TextureRect.ExpandModeEnum.IgnoreSize,
			StretchMode = TextureRect.StretchModeEnum.Scale,
		};
		view.SetAnchorsPreset(Control.LayoutPreset.BottomWide);
		view.OffsetLeft = 10;
		view.OffsetTop = -250;
		view.OffsetBottom = -10;
		_scopeCaption = new Label { Position = new Vector2(8, 4), Modulate = new Color(.6f, 1, .65f, .8f) };
		view.AddChild(_scopeCaption);
		layer.AddChild(view);
		_scopeView = view;
		panel.Resized += LayoutScope;
		UpdateScope();
		box.AddChild(new HSeparator());

		box.AddChild(Row("Volume", Percent(_audio.Volume, x => _audio.Volume = x)));
		box.AddChild(Row("Whistle", Percent(_audio.Whistle, x => _audio.Whistle = x)));
		box.AddChild(new Label
		{
			Text = "Right drag: look around · Wheel: zoom\nH: hide this panel · F11: full screen",
			Modulate = new Color(1, 1, 1, .55f),
		});
	}

	// A 0-100% slider and its value label, starting at value (0-1).
	static Control[] Percent(float value, Action<float> changed)
	{
		var slider = new HSlider { MinValue = 0, MaxValue = 100, Step = 1, SizeFlagsHorizontal = Control.SizeFlags.ExpandFill };
		var label = new Label { CustomMinimumSize = new Vector2(44, 0), HorizontalAlignment = HorizontalAlignment.Right };
		slider.ValueChanged += x =>
		{
			changed((float)x / 100);
			label.Text = x + "%";
		};
		slider.Value = Math.Round(value * 100);
		label.Text = slider.Value + "%";
		return new Control[] { slider, label };
	}

	// The waveform monitor fills the bottom left of the panel.
	void LayoutScope()
	{
		if (_scopeView != null) _scopeView.OffsetRight = _panel.Visible ? -_panel.Size.X - 10 : -10;
	}

	void UpdateScope()
	{
		int line = (int)_scopeLine.Value - 1;
		bool on = _scopeOn.ButtonPressed;
		_tv.ScopeLine = on ? line : -1;
		_screen.SetShaderParameter("marker_line", on ? line : -1);
		_scopeView.Visible = on;
		_scopeLineText.Text = (line + 1).ToString();
		_scopeCaption.Text = $"Line {line + 1}   10 µs/div   100 mV/div   0 V = blanking";
	}

	static HBoxContainer Row(string name, params Control[] controls)
	{
		var row = new HBoxContainer();
		row.AddChild(new Label { Text = name, CustomMinimumSize = new Vector2(104, 0) });
		foreach (var c in controls)
		{
			if (c is OptionButton) c.SizeFlagsHorizontal = Control.SizeFlags.ExpandFill;
			row.AddChild(c);
		}
		return row;
	}

	void TogglePause()
	{
		_tv.Playing = !_tv.Playing;
		_card.Running = _tv.Playing;
		_video.Paused = !_tv.Playing;
		_pause.Text = _tv.Playing ? "Pause" : "Play";
	}

	public override void _Process(double delta)
	{
		// Letterbox the video into the 360×270 picture once its size is known.
		if (_video.Visible && _video.GetVideoTexture() is { } tex && tex.GetWidth() > 0)
		{
			float k = Math.Min(AnalogTv.Width / (float)tex.GetWidth(), AnalogTv.Height / (float)tex.GetHeight());
			var size = new Vector2(tex.GetWidth() * k, tex.GetHeight() * k);
			_video.Size = size;
			_video.Position = (new Vector2(AnalogTv.Width, AnalogTv.Height) - size) / 2;
		}
		if (_shot != null)
		{
			_frames++;
			if (_frames == 30) _benchStart = Time.GetTicksUsec();
			if (_frames == _shotFrame) SaveShot();
		}
	}

	public override void _UnhandledInput(InputEvent e)
	{
		switch (e)
		{
			case InputEventMouseMotion m when (m.ButtonMask & MouseButtonMask.Right) != 0:
				_yaw = Math.Clamp(_yaw - m.Relative.X * .005f, -1.2f, 1.2f);
				_pitch = Math.Clamp(_pitch + m.Relative.Y * .005f, -.5f, .9f);
				UpdateCamera();
				break;
			case InputEventMouseButton { Pressed: true, ButtonIndex: MouseButton.WheelUp }:
				_dist = Math.Max(_minDist, _dist * .9f);
				UpdateCamera();
				break;
			case InputEventMouseButton { Pressed: true, ButtonIndex: MouseButton.WheelDown }:
				_dist = Math.Min(_maxDist, _dist / .9f);
				UpdateCamera();
				break;
			case InputEventKey { Pressed: true, Echo: false, Keycode: Key.H }:
				_panel.Visible = !_panel.Visible;
				UpdateCamera();
				break;
			case InputEventKey { Pressed: true, Echo: false, Keycode: Key.F11 }:
				DisplayServer.WindowSetMode(DisplayServer.WindowGetMode() == DisplayServer.WindowMode.Fullscreen
					? DisplayServer.WindowMode.Windowed : DisplayServer.WindowMode.Fullscreen);
				break;
		}
	}

	// Command-line options after "--", for checking the picture without the editor:
	//   --source=<index>  --set=snow:40,hsync:20  --zoom=<factor>  --hide-panel  --shot=<path.png>  --frames=<n>
	//   --scope=<line 1-270> (waveform monitor on that line)
	// --shot saves the window and the chain's 360×270 picture (<path>_picture.png) after n frames (default 90),
	// prints the average frame time, then quits.
	void ApplyArgs()
	{
		int source = _sources.Count > 1 ? 1 : 0;
		foreach (var arg in OS.GetCmdlineUserArgs())
		{
			var kv = arg.Split('=', 2);
			var val = kv.Length > 1 ? kv[1] : "";
			switch (kv[0])
			{
				case "--source": source = Math.Clamp(int.Parse(val), 0, _sources.Count - 1); break;
				case "--set":
					foreach (var pair in val.Split(',', StringSplitOptions.RemoveEmptyEntries))
					{
						var p = pair.Split(':');
						if (_set.TryGetValue(p[0], out var set)) set(double.Parse(p[1], System.Globalization.CultureInfo.InvariantCulture));
					}
					break;
				case "--zoom": _dist /= float.Parse(val, System.Globalization.CultureInfo.InvariantCulture); UpdateCamera(); break;
				case "--scope": _scopeLine.Value = int.Parse(val); _scopeOn.ButtonPressed = true; break;
				case "--hide-panel": _panel.Visible = false; UpdateCamera(); break;
				case "--shot": _shot = val; break;
				case "--frames": _shotFrame = Math.Max(31, int.Parse(val)); break;
			}
		}
		_sourcePicker.Select(source);
		SelectSource(source);
	}

	void SaveShot()
	{
		GD.Print($"frame time {(Time.GetTicksUsec() - _benchStart) / 1000.0 / (_shotFrame - 30):F1} ms");
		GetViewport().GetTexture().GetImage().SavePng(_shot);
		_tv.Output.GetImage().SavePng(_shot.Replace(".png", "_picture.png"));
		GetTree().Quit();
	}
}
