using Godot;

namespace AnalogTvAddon;

// A typed C# handle on the GDScript AnalogTVAudio node (addons/analog_tv/analog_tv_audio.gd): the set's sound,
// driven by an AnalogTv. Add Node to the scene tree, then Route() the players that carry the programme sound.
public sealed class AnalogTvAudio
{
	public Node Node { get; }

	public AnalogTvAudio(AnalogTv tv)
	{
		Node = GD.Load<GDScript>(AnalogTv.Dir + "analog_tv_audio.gd").New().As<Node>();
		Node.Set("tv", tv.Node);
	}

	// The volume knob, 0-1: everything from the speaker, not the chassis whistle and hum.
	public float Volume
	{
		get => Node.Get("volume").AsSingle();
		set => Node.Set("volume", value);
	}

	// Chassis whistle and hum level, 0-1.
	public float Whistle
	{
		get => Node.Get("whistle").AsSingle();
		set => Node.Set("whistle", value);
	}

	// Ignore the reception faults, as when comparing with the clean signal.
	public bool Clean
	{
		get => Node.Get("clean").AsBool();
		set => Node.Set("clean", value);
	}

	public StringName OutputBus
	{
		get => Node.Get("output_bus").AsStringName();
		set => Node.Set("output_bus", value);
	}

	public StringName ProgrammeBus => Node.Call("get_programme_bus").AsStringName();

	// Plays a VideoStreamPlayer's or AudioStreamPlayer's sound through the set.
	public void Route(Node player) => Node.Call("route", player);
}
