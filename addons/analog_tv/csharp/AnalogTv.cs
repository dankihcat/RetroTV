using System.Collections.Generic;
using System.Linq;
using Godot;

namespace AnalogTvAddon;

// A typed C# handle on the GDScript AnalogTV node (addons/analog_tv/analog_tv.gd), for .NET projects. It creates
// the node; add Node to the scene tree, then use the properties instead of Get/Set by name.
public sealed class AnalogTv
{
	public const int Width = 360, Height = 270;  // as WIDTH and HEIGHT in analog_tv.gd and the shaders
	internal const string Dir = "res://addons/analog_tv/";

	static readonly Godot.Collections.Dictionary SettingsConstants =
		GD.Load<Script>(Dir + "analog_tv_settings.gd").GetScriptConstantMap();

	// The fault ids in the order of the web mixer, and their default strengths (0-1).
	public static readonly string[] Ids = SettingsConstants["IDS"].AsStringArray();
	// The encodings the enc setting picks from, by index (0: none).
	public static readonly string[] Encodings = SettingsConstants["ENCODINGS"].AsStringArray();
	public static readonly IReadOnlyDictionary<string, float> Defaults = SettingsConstants["DEFAULTS"]
		.AsGodotDictionary().ToDictionary(kv => kv.Key.AsString(), kv => kv.Value.AsSingle());

	public Node Node { get; }

	public AnalogTv()
	{
		Node = GD.Load<GDScript>(Dir + "analog_tv.gd").New().As<Node>();
	}

	// Strength of one fault by id (see Ids), 0-1.
	public float this[string id]
	{
		get => Settings.Get(id).AsSingle();
		set => Settings.Set(id, value);
	}

	public Resource Settings
	{
		get => Node.Get("settings").As<Resource>();
		set => Node.Set("settings", value);
	}

	public bool Playing
	{
		get => Node.Get("playing").AsBool();
		set => Node.Set("playing", value);
	}

	public Texture2D InputTexture
	{
		get => Node.Get("input_texture").As<Texture2D>();
		set => Node.Set("input_texture", value);
	}

	public bool KeepAspect
	{
		get => Node.Get("keep_aspect").AsBool();
		set => Node.Set("keep_aspect", value);
	}

	// Picture line (0-269) the waveform monitor shows in Scope; -1 turns it off.
	public int ScopeLine
	{
		get => Node.Get("scope_line").AsInt32();
		set => Node.Set("scope_line", value);
	}

	public SubViewport SourceViewport => Node.Get("source_viewport").As<SubViewport>();
	public Texture2D Source => Node.Call("get_source_texture").As<Texture2D>();
	public Texture2D Output => Node.Call("get_output_texture").As<Texture2D>();
	public Texture2D Scope => Node.Call("get_scope_texture").As<Texture2D>();

	public void ResetToDefaults() => Settings.Call("reset");
}
