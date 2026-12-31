package backend;

// Joins Arabic letters and flips them right-to-left (FlxText can't do it by itself)
class Arabic
{
	// letter => [isolated form, number of forms]
	static var forms:Map<Int, Array<Int>> = [
		0x621=>[0xFE80,1], 0x622=>[0xFE81,2], 0x623=>[0xFE83,2], 0x624=>[0xFE85,2], 0x625=>[0xFE87,2], 0x626=>[0xFE89,4],
		0x627=>[0xFE8D,2], 0x628=>[0xFE8F,4], 0x629=>[0xFE93,2], 0x62A=>[0xFE95,4], 0x62B=>[0xFE99,4], 0x62C=>[0xFE9D,4],
		0x62D=>[0xFEA1,4], 0x62E=>[0xFEA5,4], 0x62F=>[0xFEA9,2], 0x630=>[0xFEAB,2], 0x631=>[0xFEAD,2], 0x632=>[0xFEAF,2],
		0x633=>[0xFEB1,4], 0x634=>[0xFEB5,4], 0x635=>[0xFEB9,4], 0x636=>[0xFEBD,4], 0x637=>[0xFEC1,4], 0x638=>[0xFEC5,4],
		0x639=>[0xFEC9,4], 0x63A=>[0xFECD,4], 0x641=>[0xFED1,4], 0x642=>[0xFED5,4], 0x643=>[0xFED9,4], 0x644=>[0xFEDD,4],
		0x645=>[0xFEE1,4], 0x646=>[0xFEE5,4], 0x647=>[0xFEE9,4], 0x648=>[0xFEED,2], 0x649=>[0xFEEF,2], 0x64A=>[0xFEF1,4]
	];
	static var lamAlef:Map<Int, Int> = [0x622=>0xFEF5, 0x623=>0xFEF7, 0x625=>0xFEF9, 0x627=>0xFEFB];

	public static function font():String
	{
		var path:String = Paths.font('arabic.ttf');
		return openfl.utils.Assets.exists(path) ? path : Paths.font('vcr.ttf');
	}

	public static function shape(text:String):String
	{
		var found:Bool = false;
		for (i in 0...text.length)
			if (forms.exists(text.charCodeAt(i))) { found = true; break; }
		if (!found) return text;
		return [for (line in text.split('\n')) shapeLine(line)].join('\n');
	}

	static function shapeLine(line:String):String
	{
		var codes:Array<Int> = [];
		for (i in 0...line.length)
		{
			var c:Int = line.charCodeAt(i);
			if (c < 0x64B || c > 0x65F) codes.push(c); // drop harakat
		}

		var out:Array<Int> = [];
		var joinPrev:Bool = false; // previous letter connects forward
		var i:Int = 0;
		while (i < codes.length)
		{
			var c:Int = codes[i];
			var info = forms.get(c);
			if (info == null)
			{
				out.push(c);
				joinPrev = false;
			}
			else if (c == 0x644 && i + 1 < codes.length && lamAlef.exists(codes[i + 1]))
			{
				out.push(lamAlef.get(codes[i + 1]) + (joinPrev ? 1 : 0));
				joinPrev = false;
				i++;
			}
			else
			{
				var prev:Bool = joinPrev && info[1] > 1;
				var nextInfo = (i + 1 < codes.length) ? forms.get(codes[i + 1]) : null;
				var next:Bool = info[1] == 4 && nextInfo != null && nextInfo[1] > 1;
				out.push(info[0] + (next ? (prev ? 3 : 2) : (prev ? 1 : 0)));
				joinPrev = next;
			}
			i++;
		}

		out.reverse();
		var result:String = [for (c in out) String.fromCharCode(c)].join('');
		// keep English words and numbers left-to-right
		return ~/[A-Za-z0-9]([A-Za-z0-9 .,:\/%_-]*[A-Za-z0-9%])?/g.map(result, function(r)
		{
			var chars = r.matched(0).split('');
			chars.reverse();
			return chars.join('');
		});
	}
}
