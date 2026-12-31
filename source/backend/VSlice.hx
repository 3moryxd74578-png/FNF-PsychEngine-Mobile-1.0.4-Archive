package backend;

import haxe.Json;

/** V-Slice character support: converts V-Slice JSON to Psych's format at load time. **/
class VSlice
{
	public static inline var DEATH_SUFFIX:String = ':death';

	public static function fileName(char:String):String
		return char.endsWith(DEATH_SUFFIX) ? char.substr(0, char.length - DEATH_SUFFIX.length) : char;

	public static function isVSlice(json:Dynamic):Bool
		return json != null && json.assetPath != null && json.image == null;

	static function cleanPath(path:String):String
	{
		var colon:Int = path.indexOf(':');
		return (colon > -1 ? path.substr(colon + 1) : path).trim();
	}

	public static function hasDeath(json:Dynamic):Bool
	{
		if (!isVSlice(json)) return false;
		var anims:Array<Dynamic> = json.animations;
		for (a in anims) if (a.name == 'firstDeath') return true;
		return false;
	}

	static function hasImage(key:String):Bool
		return Paths.fileExists('images/$key/Animation.json', TEXT) || Paths.fileExists('images/$key.png', IMAGE);

	/** Tries the JSON path first, then the usual folder spellings. **/
	public static function resolveImage(path:String, char:String):String
	{
		var rest:String = path.substr(path.lastIndexOf('/') + 1);
		var name:String = fileName(char);
		for (key in [path, 'characters/$rest', 'Characters/$rest', 'characters/$name', 'Characters/$name'])
			if (hasImage(key)) return key;
		return null;
	}

	/** Psych JSON is returned untouched. **/
	public static function parse(raw:String, char:String = '', isPlayer:Bool = false):Dynamic
		return convert(Json.parse(raw), char, isPlayer);

	public static function convert(json:Dynamic, char:String = '', isPlayer:Bool = false):Dynamic
	{
		if (!isVSlice(json)) return json;

		var death:Bool = char.endsWith(DEATH_SUFFIX);
		var mainPath:String = cleanPath(json.assetPath);
		var target:String = mainPath;
		var source:Array<Dynamic> = json.animations;

		if (death)
			for (a in source)
				if (a.name == 'firstDeath' && a.assetPath != null) target = cleanPath(a.assetPath);

		var images:Array<String> = [target];
		var anims:Array<Dynamic> = [];
		var sparrow:Bool = (json.renderType == null || json.renderType == 'sparrow' || json.renderType == 'multisparrow' || json.renderType == 'packer');

		for (a in source)
		{
			var path:String = a.assetPath != null ? cleanPath(a.assetPath) : mainPath;
			// Sparrow sheets can be merged. An animate atlas character holds only one atlas.
			if (sparrow && !death)
			{
				if (!images.contains(path)) images.push(path);
			}
			else if (path != target) continue;

			anims.push({
				anim: a.name,
				name: a.prefix,
				fps: a.frameRate != null ? Std.int(a.frameRate) : 24,
				loop: a.looped == true,
				indices: a.frameIndices != null ? a.frameIndices : [],
				offsets: a.offsets != null ? a.offsets : [0, 0]
			});
		}

		var pos:Array<Float> = json.offsets != null ? json.offsets : [0, 0];
		var cam:Array<Float> = json.cameraOffsets != null ? json.cameraOffsets : [0, 0];
		var icon:String = fileName(char);
		if (json.healthIcon != null && json.healthIcon.id != null) icon = json.healthIcon.id;

		return {
			animations: anims,
			image: images.join(','),
			scale: json.scale != null ? json.scale : 1,
			sing_duration: json.singTime != null ? json.singTime : 8,
			healthicon: icon,
			position: [pos[0], pos[1]],
			// Psych mirrors the camera X offset for the player side.
			camera_position: [isPlayer ? -cam[0] : cam[0], cam[1]],
			flip_x: json.flipX == true,
			no_antialiasing: json.isPixel == true,
			healthbar_colors: [161, 161, 161],
			vocals_file: ''
		};
	}

	static var lastText:String = null;
	static var lastData:Dynamic = null;

	/** Frames of a main-timeline label (V-Slice "prefix"), or null if `name` is a symbol. **/
	public static function labelFrames(animationJson:String, name:String):{symbol:String, frames:Array<Int>}
	{
		if (animationJson == null) return null;
		if (animationJson != lastText) // atlases are large, parse each one once
		{
			lastData = Json.parse(animationJson.charCodeAt(0) == 0xFEFF ? animationJson.substr(1) : animationJson);
			lastText = animationJson;
		}
		var data:Dynamic = lastData;
		var pick = function(o:Dynamic, a:String, b:String):Dynamic {
			if (o == null) return null;
			var v:Dynamic = Reflect.field(o, a);
			return v != null ? v : Reflect.field(o, b);
		};

		var symbols:Array<Dynamic> = pick(pick(data, 'SD', 'SYMBOL_DICTIONARY'), 'S', 'Symbols');
		if (symbols != null)
			for (s in symbols) if (pick(s, 'SN', 'SYMBOL_name') == name) return null;

		var main:Dynamic = pick(data, 'AN', 'ANIMATION');
		var layers:Array<Dynamic> = pick(pick(main, 'TL', 'TIMELINE'), 'L', 'LAYERS');
		if (layers == null) return null;
		for (layer in layers)
		{
			var keys:Array<Dynamic> = pick(layer, 'FR', 'Frames');
			for (key in keys)
			{
				if (pick(key, 'N', 'name') != name) continue;
				var start:Int = pick(key, 'I', 'index');
				var length:Int = pick(key, 'DU', 'duration');
				return {symbol: pick(main, 'SN', 'SYMBOL_name'), frames: [for (i in 0...length) start + i]};
			}
		}
		return null;
	}
}
