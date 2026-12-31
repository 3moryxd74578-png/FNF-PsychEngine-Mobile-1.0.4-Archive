package states.editors.content;

import flixel.FlxBasic;
import backend.StageData;
import states.editors.content.MetaNote;
import objects.Character;
import psychlua.ModchartSprite;

// Stage and characters drawn behind the Chart Editor grid.
// Supports stage .json objects and simple .lua stage scripts (sprites made in onCreate/onCreatePost).
class StagePreview extends FlxTypedGroup<FlxBasic>
{
	static var SING:Array<String> = ['singLEFT', 'singDOWN', 'singUP', 'singRIGHT'];

	var cam:FlxCamera;
	var dad:Character;
	var bf:Character;
	var gf:Character;

	var builtKey:String = null;
	var lastPos:Float = 0;
	var lastBeat:Int = -999;
	var singLeft:Map<Character, Float> = new Map();
	var sprites:Map<String, ModchartSprite> = new Map();
	var centerX:Float = 640;
	var centerY:Float = 360;
	var stageData:StageFile;
	var cache:Map<String, Character> = new Map();

	public function new(cam:FlxCamera)
	{
		super();
		this.cam = cam;
		cameras = [cam];
	}

	function build()
	{
		forEach(function(obj:FlxBasic) obj.destroy());
		clear();
		sprites.clear();
		singLeft.clear();
		cache.clear();
		dad = bf = gf = null;

		var song = PlayState.SONG;
		var data:StageFile = StageData.getStageFile(song.stage);
		if(data == null) data = StageData.dummy();
		stageData = data;

		var oldLevel:String = Paths.currentLevel;
		if(data.directory != null && data.directory.length > 0) Paths.setCurrentLevel(data.directory);

		try
		{
			if(!data.hide_girlfriend)
			{
				var name:String = (song.gfVersion != null && song.gfVersion.length > 0) ? song.gfVersion : 'gf';
				gf = makeChar(name, data.girlfriend, false);
				gf.scrollFactor.set(0.95, 0.95);
			}

			var gfIsDad:Bool = song.player2.startsWith('gf');
			dad = makeChar(song.player2, gfIsDad ? data.girlfriend : data.opponent, false);
			bf = makeChar(song.player1, data.boyfriend, true);

			// week 1 stage is built in code, not in its .json
			if(song.stage == 'stage' && (data.objects == null || data.objects.length < 1))
			{
				makeBG('stageback', -600, -200, 0.9, 1);
				makeBG('stagefront', -650, 600, 0.9, 1.1);
				makeBG('stagecurtains', -500, -300, 1.3, 0.9);
			}

			if(data.objects != null && data.objects.length > 0)
				StageData.addObjectsToState(data.objects, gf, dad, bf, this);
			else
			{
				if(gf != null) add(gf);
				add(dad);
				add(bf);
			}

			#if LUA_ALLOWED
			runLua(song.stage);
			#end

			if(gf != null) cache.set('2:' + gf.curCharacter, gf);
			cache.set('1:' + dad.curCharacter, dad);
			cache.set('0:' + bf.curCharacter, bf);
		}
		catch(e:Dynamic)
			trace('Stage preview error: $e');

		Paths.currentLevel = oldLevel;

		if(dad != null && bf != null)
		{
			var a = dad.getMidpoint();
			var b = bf.getMidpoint();
			centerX = (a.x + b.x) / 2;
			centerY = (a.y + b.y) / 2;

			// keep both singers visible on each side of the grid
			cam.zoom = FlxMath.bound(700 / Math.max(Math.abs(b.x - a.x), 1), 0.35, 1.1);
			a.put();
			b.put();
		}
		cam.scroll.set(centerX - cam.width / 2, centerY - cam.height / 2);
	}

	function makeBG(image:String, x:Float, y:Float, scroll:Float, scale:Float)
	{
		var spr:FlxSprite = new FlxSprite(x, y).loadGraphic(Paths.image(image));
		spr.scrollFactor.set(scroll, scroll);
		spr.scale.set(scale, scale);
		spr.updateHitbox();
		add(spr);
	}

	// 0 = boyfriend, 1 = dad, 2 = girlfriend
	function swapChar(type:Int, name:String)
	{
		var old:Character = (type == 0) ? bf : (type == 1 ? dad : gf);
		if(old == null || old.curCharacter == name) return;

		var char:Character = cache.get('$type:$name');
		if(char == null)
		{
			var pos:Array<Dynamic> = (type == 0) ? stageData.boyfriend : (type == 1 ? stageData.opponent : stageData.girlfriend);
			if(type == 1 && name.startsWith('gf')) pos = stageData.girlfriend;
			char = makeChar(name, pos, type == 0);
			char.scrollFactor.copyFrom(old.scrollFactor);
			insert(members.indexOf(old) + 1, char);
			cache.set('$type:$name', char);
		}
		old.visible = false;
		char.visible = true;
		singLeft.remove(old);
		char.dance();

		if(type == 0) bf = char;
		else if(type == 1) dad = char;
		else gf = char;
	}

	// Which characters should be on screen at this time (works when seeking too)
	function applyCharacterEvents(events:Array<EventMetaNote>, pos:Float)
	{
		var song = PlayState.SONG;
		var names:Array<String> = [song.player1, song.player2, song.gfVersion];
		var times:Array<Float> = [-1e9, -1e9, -1e9];
		for (event in events)
		{
			if(event == null || event.strumTime > pos) continue;
			for (data in event.events)
			{
				if(data[0] != 'Change Character') continue;
				var type:Int = switch(Std.string(data[1]).toLowerCase().trim())
				{
					case 'gf' | 'girlfriend' | '2': 2;
					case 'dad' | 'opponent' | '1': 1;
					default: 0;
				}
				var name:String = Std.string(data[2]).trim();
				if(name.length > 0 && event.strumTime >= times[type])
				{
					times[type] = event.strumTime;
					names[type] = name;
				}
			}
		}
		for (type => name in names)
			if(name != null && name.length > 0) swapChar(type, name);
	}

	// Hey! and Play Animation, fired once when the song passes them
	function runAnimEvents(events:Array<EventMetaNote>, pos:Float)
	{
		for (event in events)
		{
			if(event == null || event.strumTime <= lastPos || event.strumTime > pos) continue;
			for (data in event.events)
			{
				var v1:String = data[1] != null ? Std.string(data[1]).trim() : '';
				var v2:String = data[2] != null ? Std.string(data[2]).trim() : '';
				switch(data[0])
				{
					case 'Hey!':
						var who:String = v1.toLowerCase();
						var time:Null<Float> = Std.parseFloat(v2);
						var ms:Float = (Math.isNaN(time) || time <= 0 ? 0.6 : time) * 1000;
						if(who != 'bf' && who != 'boyfriend' && who != '0') playFor(gf != null ? gf : dad, 'cheer', ms);
						if(who != 'gf' && who != 'girlfriend' && who != '1') playFor(bf, 'hey', ms);
					case 'Play Animation':
						var char:Character = switch(v2.toLowerCase())
						{
							case 'bf' | 'boyfriend' | '1': bf;
							case 'gf' | 'girlfriend' | '2': gf;
							default: dad;
						}
						playFor(char, v1, 800);
				}
			}
		}
	}

	function playFor(char:Character, anim:String, ms:Float)
	{
		if(char == null || !char.hasAnimation(anim)) return;
		char.playAnim(anim, true);
		singLeft.set(char, ms);
	}

	function makeChar(name:String, pos:Array<Dynamic>, isPlayer:Bool):Character
	{
		var char:Character = new Character(0, 0, name, isPlayer);
		char.setPosition(pos[0] + char.positionArray[0], pos[1] + char.positionArray[1]);
		return char;
	}

	// Call every frame from the editor
	public function sync(notes:Array<MetaNote>, events:Array<EventMetaNote>, curSec:Int, curBeat:Int, playing:Bool, elapsed:Float)
	{
		var song = PlayState.SONG;
		if(song == null || !visible) return;

		var key:String = [song.stage, song.player1, song.player2, song.gfVersion].join('|');
		if(key != builtKey)
		{
			builtKey = key;
			build();
		}

		var pos:Float = Conductor.songPosition;
		if(dad == null || bf == null) return;
		applyCharacterEvents(events, pos);
		if(playing && pos >= lastPos) runAnimEvents(events, pos);
		var section = song.notes[curSec];
		var mustHit:Bool = (section != null && section.mustHitSection == true);

		if(playing && pos >= lastPos)
		{
			for (note in notes)
			{
				if(note == null || note.isEvent || note.strumTime <= lastPos || note.strumTime > pos) continue;

				var type:String = note.songData[3] != null ? Std.string(note.songData[3]) : '';
				if(type == 'No Animation') continue;

				var char:Character = note.mustPress ? bf : dad;
				if(gf != null && (type == 'GF Sing' || (section != null && section.gfSection == true && note.mustPress == mustHit)))
					char = gf;
				if(char == null) continue;

				var anim:String = SING[Std.int(note.songData[1]) % 4];
				var alt:String = (type == 'Alt Animation') ? '-alt' : '';
				char.playAnim(char.hasAnimation(anim + alt) ? anim + alt : anim, true);
				singLeft.set(char, Math.max(Conductor.stepCrochet * 4, note.sustainLength + Conductor.stepCrochet));
			}
		}

		var beatChanged:Bool = (curBeat != lastBeat);
		for (char in [gf, dad, bf])
		{
			if(char == null) continue;
			char.holdTimer = 0; // the preview decides when to go back to idle

			var left:Null<Float> = singLeft.get(char);
			if(left != null)
			{
				left -= elapsed * 1000;
				if(left > 0 && playing) singLeft.set(char, left);
				else
				{
					singLeft.remove(char);
					char.dance();
				}
			}
			else if(playing && beatChanged && curBeat % Std.int(Math.max(1, char.danceEveryNumBeats)) == 0)
				char.dance();
		}

		// small pan toward whoever's section it is
		var targetX:Float = centerX - cam.width / 2 + (mustHit ? 40 : -40);
		cam.scroll.x += (targetX - cam.scroll.x) * Math.min(1, elapsed * 4);

		lastPos = pos;
		lastBeat = curBeat;
	}

	#if LUA_ALLOWED
	function firstCharIndex():Int
	{
		var best:Int = length;
		for (char in [gf, dad, bf])
		{
			var i:Int = char != null ? members.indexOf(char) : -1;
			if(i > -1 && i < best) best = i;
		}
		return best;
	}

	function runLua(stage:String)
	{
		var path:String = Paths.getPath('stages/$stage.lua', TEXT, null, true);
		var code:String = null;
		if(FileSystem.exists(path)) code = File.getContent(path);
		else if(openfl.utils.Assets.exists(path)) code = openfl.utils.Assets.getText(path);
		if(code == null) return;

		var lua = LuaL.newstate();
		LuaL.openlibs(lua);
		var names:Array<String> = [];
		function reg(name:String, fn:Dynamic)
		{
			names.push(name);
			Lua_helper.add_callback(lua, name, fn);
		}

		reg('makeLuaSprite', function(tag:String, ?image:String = null, ?x:Float = 0, ?y:Float = 0) {
			var spr = new ModchartSprite(x, y);
			if(image != null && image.length > 0) spr.loadGraphic(Paths.image(image));
			sprites.set(tag, spr);
		});
		reg('makeAnimatedLuaSprite', function(tag:String, ?image:String = null, ?x:Float = 0, ?y:Float = 0, ?type:String = 'auto') {
			var spr = new ModchartSprite(x, y);
			if(image != null && image.length > 0) spr.frames = Paths.getAtlas(image);
			sprites.set(tag, spr);
		});
		reg('makeGraphic', function(tag:String, ?w:Float = 256, ?h:Float = 256, ?color:String = 'FFFFFF') {
			var spr = sprites.get(tag);
			if(spr != null) spr.makeGraphic(Std.int(w), Std.int(h), CoolUtil.colorFromString(color));
		});
		reg('addAnimationByPrefix', function(tag:String, name:String, prefix:String, ?fps:Float = 24, ?loop:Bool = true) {
			var spr = sprites.get(tag);
			if(spr == null) return;
			spr.animation.addByPrefix(name, prefix, Std.int(fps), loop);
			if(spr.animation.curAnim == null) spr.playAnim(name, true);
		});
		reg('playAnim', function(tag:String, name:String, ?forced:Bool = false) {
			var spr = sprites.get(tag);
			if(spr != null) spr.playAnim(name, forced);
		});
		reg('setScrollFactor', function(tag:String, x:Float, y:Float) {
			var spr = sprites.get(tag);
			if(spr != null) spr.scrollFactor.set(x, y);
		});
		reg('scaleObject', function(tag:String, x:Float, y:Float, ?updateBox:Bool = true) {
			var spr = sprites.get(tag);
			if(spr == null) return;
			spr.scale.set(x, y);
			if(updateBox) spr.updateHitbox();
		});
		reg('setGraphicSize', function(tag:String, ?w:Float = 0, ?h:Float = 0) {
			var spr = sprites.get(tag);
			if(spr == null) return;
			spr.setGraphicSize(Std.int(w), Std.int(h));
			spr.updateHitbox();
		});
		reg('updateHitbox', function(tag:String) {
			var spr = sprites.get(tag);
			if(spr != null) spr.updateHitbox();
		});
		reg('setProperty', function(variable:String, value:Dynamic) {
			var parts:Array<String> = variable.split('.');
			var obj:Dynamic = sprites.get(parts.shift());
			if(obj == null || parts.length < 1) return;
			var last:String = parts.pop();
			for (part in parts) obj = Reflect.getProperty(obj, part);
			Reflect.setProperty(obj, last, value);
		});
		reg('addLuaSprite', function(tag:String, ?inFront:Bool = false) {
			var spr = sprites.get(tag);
			if(spr == null || members.indexOf(spr) > -1) return;
			if(inFront) add(spr);
			else insert(firstCharIndex(), spr);
		});

		// any other engine function does nothing instead of stopping the script
		var setup:String = "setmetatable(_G, {__index = function() return function() end end})\n"
			+ 'screenWidth = ${FlxG.width}\nscreenHeight = ${FlxG.height}\n'
			+ 'lowQuality = ${ClientPrefs.data.lowQuality}\nisStoryMode = false\nshadersEnabled = false';
		LuaL.dostring(lua, setup);

		if(LuaL.dostring(lua, code) != 0) trace('Stage lua: ' + Lua.tostring(lua, -1));
		for (func in ['onCreate', 'onCreatePost'])
			if(LuaL.dostring(lua, '$func()') != 0) trace('Stage lua: ' + Lua.tostring(lua, -1));

		Lua.close(lua);
		for (name in names) Lua_helper.callbacks.remove(name);
	}
	#end
}
