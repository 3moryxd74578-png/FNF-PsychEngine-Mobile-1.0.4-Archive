package objects;

import flixel.group.FlxSpriteGroup;

// Slanted moving tapes with song names
class SongStrips extends FlxSpriteGroup
{
	var texts:Array<FlxText> = [];
	var widths:Array<Float> = [];

	public function new(names:Array<String>)
	{
		super();
		if (names == null || names.length < 1) names = ['FRIDAY NIGHT FUNKIN'];

		for (row in 0...3)
		{
			var line:String = '';
			var i:Int = row;
			while (line.length < 90)
				line += names[i++ % names.length].toUpperCase() + '  *  ';

			var y:Float = 110 + row * 220;
			var tape:FlxSprite = new FlxSprite(-100, y).makeGraphic(FlxG.width + 200, 56, FlxColor.BLACK);
			tape.alpha = 0.35;
			tape.angle = -4;
			add(tape);

			// two copies, one after the other, so the loop has no gap
			for (copy in 0...2)
			{
				var text:FlxText = new FlxText(0, y + 10, 0, line, 30);
				text.setFormat(Paths.font('vcr.ttf'), 30, FlxColor.WHITE);
				text.alpha = 0.45;
				text.x = copy * text.width;
				add(text);
				texts.push(text);
				widths.push(text.width);
			}
		}
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		for (i in 0...texts.length)
		{
			var text:FlxText = texts[i];
			var dir:Int = (Std.int(i / 2) == 1) ? 1 : -1;
			text.x += dir * 70 * elapsed;
			if (dir < 0 && text.x <= -widths[i]) text.x += widths[i] * 2;
			else if (dir > 0 && text.x >= widths[i]) text.x -= widths[i] * 2;
		}
	}
}
