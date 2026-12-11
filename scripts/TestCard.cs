using System;
using AnalogTvAddon;
using Godot;

namespace RetroTV;

// The web version's test card at 360×270: 75% colour bars, a grey staircase, a circle with a cross, the clock and
// "ON AIR" with three gratings. Redrawn when the second changes.
public partial class TestCard : Node2D
{
	const int W = AnalogTv.Width, H = AnalogTv.Height;
	static readonly Color Light = Color.Color8(0xeb, 0xeb, 0xeb), Dark = Color.Color8(0x10, 0x10, 0x10);
	static readonly string[] Bars = { "#bfbfbf", "#bfbf00", "#00bfbf", "#00bf00", "#bf00bf", "#bf0000", "#0000bf", "#101010" };

	public bool Running = true;
	string _stamp = "";
	readonly SystemFont _font = new() { FontNames = new[] { "Arial", "Helvetica", "Liberation Sans" }, FontWeight = 700 };

	public override void _Process(double delta)
	{
		if (!Running) return;
		var hms = DateTime.Now.ToString("HH:mm:ss");
		if (hms == _stamp) return;
		_stamp = hms;
		QueueRedraw();
	}

	public override void _Draw()
	{
		int bh = (int)Math.Round(H * .6), sh = (int)Math.Round(H * .14), y0 = bh + sh;
		for (int i = 0; i < 8; i++)
			DrawRect(new Rect2((float)Math.Round(i * W / 8.0), 0, (float)Math.Ceiling(W / 8.0) + 1, bh), Color.FromHtml(Bars[i]));
		for (int i = 0; i < 6; i++)
		{
			float v = (float)Math.Round(16 + i * 219 / 5.0) / 255f;
			DrawRect(new Rect2((float)Math.Round(i * W / 6.0), bh, (float)Math.Ceiling(W / 6.0) + 1, sh), new Color(v, v, v));
		}
		DrawRect(new Rect2(0, y0, W, H - y0), Dark);
		DrawString(_font, new Vector2(16, y0 + (H - y0) / 2f + 1 + 11), "ON AIR", HorizontalAlignment.Left, -1, 30, Light);
		foreach (var (a, b, p) in new[] { (150, 205, 8), (212, 262, 6), (270, 342, 4) })
			for (int x = a; x < b; x += p)
				DrawRect(new Rect2(x, y0 + 12, p / 2f, H - y0 - 24), Light);
		var c = new Vector2(W / 2f, bh / 2f + 18);
		DrawArc(c, 92, 0, Mathf.Tau, 96, Light, 3);
		DrawLine(new Vector2(W / 2f, 8), new Vector2(W / 2f, bh + sh - 8), Light, 2);
		DrawLine(new Vector2(W / 2f - 120, c.Y), new Vector2(W / 2f + 120, c.Y), Light, 2);
		DrawRect(new Rect2(W / 2f - 58, bh / 2f + 30, 116, 30), Dark);
		DrawString(_font, new Vector2(W / 2f - 58, bh / 2f + 46 + 9), _stamp, HorizontalAlignment.Center, 116, 24, Light);
	}
}
