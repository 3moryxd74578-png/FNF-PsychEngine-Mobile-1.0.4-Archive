package backend;

/** Joins Arabic letters and puts them in visual order, because FlxText is left to right. **/
class Arabic
{
	// letter => [first presentation form, number of forms]
	static var forms:Map<Int, Array<Int>> = null;

	static function build()
	{
		forms = new Map();
		var counts:Array<Int> = [1,2,2,2,2,4,2,4,2,4,4,4,4,4,2,2,2,2,4,4,4,4,4,4,4,4];
		var next:Int = 0xFE80;
		for (i in 0...counts.length) // U+0621 .. U+063A
		{
			forms.set(0x0621 + i, [next, counts[i]]);
			next += counts[i];
		}
		counts = [4,4,4,4,4,4,4,2,2,4]; // U+0641 .. U+064A
		next = 0xFED1;
		for (i in 0...counts.length)
		{
			forms.set(0x0641 + i, [next, counts[i]]);
			next += counts[i];
		}
	}

	static function isArabic(c:Int):Bool
		return (c >= 0x0600 && c <= 0x06FF) || (c >= 0xFB50 && c <= 0xFEFF);

	public static function fix(text:String):String
	{
		if (forms == null) build();
		var shaped:Array<Int> = [];
		var joinPrevious:Bool = false;
		var i:Int = 0;
		while (i < text.length)
		{
			var c:Int = text.charCodeAt(i);
			var next:Int = i + 1 < text.length ? text.charCodeAt(i + 1) : 0;
			var lamAlef:Int = switch(next) { case 0x0622: 0xFEF5; case 0x0623: 0xFEF7; case 0x0625: 0xFEF9; case 0x0627: 0xFEFB; default: 0; };
			if (c == 0x0644 && lamAlef != 0)
			{
				shaped.push(lamAlef + (joinPrevious ? 1 : 0));
				joinPrevious = false;
				i += 2;
				continue;
			}
			var f:Array<Int> = forms.get(c);
			if (f == null)
			{
				shaped.push(c);
				joinPrevious = false;
			}
			else
			{
				var before:Bool = joinPrevious && f[1] > 1;
				var after:Bool = f[1] == 4 && forms.exists(next) && forms.get(next)[1] > 1;
				var form:Int = before ? (after ? 3 : 1) : (after ? 2 : 0);
				shaped.push(f[0] + form);
				joinPrevious = after;
			}
			i++;
		}

		// Reverse for right-to-left, but keep Latin words and numbers readable
		shaped.reverse();
		var out:StringBuf = new StringBuf();
		var run:Array<Int> = [];
		for (c in shaped)
		{
			if (!isArabic(c) && c != 32) run.unshift(c);
			else
			{
				for (r in run) out.addChar(r);
				run = [];
				out.addChar(c);
			}
		}
		for (r in run) out.addChar(r);
		return out.toString();
	}

	// Used by Language.getPhrase: only lines with Arabic letters are changed, so English stays as it is
	public static function shape(text:String):String
		return [for (line in text.split('\n')) hasLetters(line) ? fix(line) : line].join('\n');

	static function hasLetters(text:String):Bool
	{
		for (i in 0...text.length)
		{
			var c:Int = text.charCodeAt(i);
			if (c >= 0x0621 && c <= 0x064A) return true;
		}
		return false;
	}

	public static inline function pick(english:String, arabic:String):String
		return ClientPrefs.data.arabic ? fix(arabic) : english;

	public static inline function font():String
		return Paths.font(ClientPrefs.data.arabic ? 'arabic.ttf' : 'vcr.ttf');
}
