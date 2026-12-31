package states.editors.content;

import backend.StageData;
import flixel.FlxObject;
import flixel.group.FlxGroup;
import flixel.group.FlxSpriteGroup;
import objects.Character;
import states.editors.content.MetaNote.EventMetaNote;

/**
 * Stage and characters drawn behind the chart grid.
 * Events that change the scene (character, camera, idle) are recalculated from the
 * song time, so scrubbing backwards works. One-shot events fire when time passes them.
 **/
class ChartStagePreview extends FlxGroup
{
	public var cam:FlxCamera;
	public var show:Array<Bool> = [true, true, true]; // opponent, player, gf

	var stageName:String = null;
	var charNames:String = '';
	var data:StageFile;
	var zoom:Float = 0.7;
	var bumpZoom:Float = 0;

	// 0 = opponent, 1 = player, 2 = gf
	var groups:Array<FlxSpriteGroup> = [];
	var current:Array<Character> = [];
	var cache:Array<Map<String, Character>> = [];

	var lastPos:Float = -1;
	var lastBeat:Int = -1;
	var lastSection:Int = -1;
	var snap:Bool = true;
	var follow:FlxObject = new FlxObject();

	public function new(cam:FlxCamera)
	{
		super();
		this.cam = cam;
		cameras = [cam];
	}

	public function sing(index:Int, noteData:Int, suffix:String = '')
	{
		var char:Character = current[index];
		if(char == null) return;
		var anim:String = ['singLEFT', 'singDOWN', 'singUP', 'singRIGHT'][noteData % 4];
		if(suffix.length > 0 && char.hasAnimation(anim + suffix)) anim += suffix;
		char.playAnim(anim, true);
		char.specialAnim = false;
		char.holdTimer = 0;
	}

	public function hey(index:Int, time:Float = 0.6)
	{
		var char:Character = current[index];
		if(char == null) return;
		var anim:String = char.hasAnimation('hey') ? 'hey' : 'cheer';
		if(!char.hasAnimation(anim)) return;
		char.playAnim(anim, true);
		char.specialAnim = true;
		char.heyTimer = time;
	}

	static function charIndex(value:String, fallback:Int = 1):Int
	{
		return switch(value.toLowerCase().trim())
		{
			case 'dad' | 'opponent': 0;
			case 'bf' | 'boyfriend': 1;
			case 'gf' | 'girlfriend': 2;
			default: fallback;
		}
	}

	function rebuild()
	{
		forEach(function(basic) basic.destroy());
		clear();
		groups = [];
		current = [];
		cache = [];
		charNames = '';
		snap = true;

		data = StageData.getStageFile(stageName);
		Paths.setCurrentLevel(data.directory != null && data.directory.length > 0 ? data.directory : 'shared');
		zoom = data.defaultZoom * 0.8;

		for (i in 0...3)
		{
			var group:FlxSpriteGroup = new FlxSpriteGroup();
			group.cameras = [cam];
			if(i == 2) group.scrollFactor.set(0.95, 0.95);
			groups.push(group);
			cache.push(new Map());
		}

		if(data.objects != null && data.objects.length > 0)
			StageData.addObjectsToState(data.objects, data.hide_girlfriend ? null : groups[2], groups[0], groups[1], this);
		else
			addVanillaBack();

		// Stages with an object list place the characters themselves
		for (i in [2, 0, 1])
			if(members.indexOf(groups[i]) < 0 && !(i == 2 && data.hide_girlfriend))
				add(groups[i]);

		if(data.objects == null || data.objects.length < 1) addVanillaFront();
	}

	function setChar(index:Int, name:String)
	{
		if(name == null || name.length < 1) name = 'gf';
		if(current[index] != null && current[index].curCharacter == name) return;

		var char:Character = cache[index].get(name);
		if(char == null)
		{
			var spot:Array<Dynamic> = [data.opponent, data.boyfriend, data.girlfriend][index];
			var scroll:Float = index == 2 ? 0.95 : 1;
			if(index == 0 && name.startsWith('gf'))
			{
				spot = data.girlfriend;
				scroll = 0.95;
			}
			char = new Character(0, 0, name, index == 1);
			char.setPosition(spot[0] + char.positionArray[0], spot[1] + char.positionArray[1]);
			groups[index].add(char);
			char.scrollFactor.set(scroll, scroll);
			cache[index].set(name, char);
		}

		for (other in cache[index]) other.visible = other.active = false;
		char.visible = char.active = true;
		current[index] = char;
		char.dance();
	}

	public function updateStage(events:Array<EventMetaNote>, section:Int, playing:Bool, elapsed:Float)
	{
		var song = PlayState.SONG;
		var newStage:String = (song.stage != null && song.stage.length > 0) ? song.stage : 'stage';
		if(newStage != stageName)
		{
			stageName = newStage;
			rebuild();
		}

		var names:String = [song.player2, song.player1, song.gfVersion].join('|');
		if(names != charNames)
		{
			charNames = names;
			current = [];
		}

		var pos:Float = Conductor.songPosition;
		var crossing:Bool = playing && pos > lastPos && pos - lastPos < 500;

		// Lasting state at this time
		var wanted:Array<String> = [song.player2, song.player1, song.gfVersion];
		var idle:Array<String> = ['', '', ''];
		var forced:Array<Float> = null;
		var gfSpeed:Int = 1;
		var fired:Array<Array<String>> = [];
		for (note in events)
		{
			if(note == null || note.strumTime > pos) continue;
			for (ev in note.events)
			{
				var v1:String = ev[1] != null ? ev[1] : '';
				var v2:String = ev[2] != null ? ev[2] : '';
				switch(ev[0])
				{
					case 'Change Character':
						var index:Int = switch(v1.toLowerCase().trim())
						{
							case '1': 0;
							case '2': 2;
							default: charIndex(v1, 1);
						}
						if(v2.length > 0) wanted[index] = v2;
					case 'Alt Idle Animation':
						idle[charIndex(v1, v1.trim() == '1' ? 0 : (v1.trim() == '2' ? 2 : 1))] = v2;
					case 'Camera Follow Pos':
						var x:Float = Std.parseFloat(v1);
						var y:Float = Std.parseFloat(v2);
						forced = (Math.isNaN(x) && Math.isNaN(y)) ? null : [Math.isNaN(x) ? 0 : x, Math.isNaN(y) ? 0 : y];
					case 'Set GF Speed':
						var speed:Null<Int> = Std.parseInt(v1);
						gfSpeed = (speed == null || speed < 1) ? 1 : speed;
					default:
						if(crossing && note.strumTime > lastPos) fired.push([ev[0], v1, v2]);
				}
			}
		}

		for (i in 0...3)
		{
			setChar(i, wanted[i]);
			var char:Character = current[i];
			char.visible = show[i] && !(i == 2 && data.hide_girlfriend);
			if(char.idleSuffix != idle[i])
			{
				char.idleSuffix = idle[i];
				char.recalculateDanceIdle();
			}
		}

		for (ev in fired) oneShot(ev[0], ev[1], ev[2]);

		var beat:Int = Math.floor(pos / Conductor.crochet);
		if(beat != lastBeat)
		{
			for (i => char in current)
			{
				var every:Int = Std.int(Math.max(1, char.danceEveryNumBeats * (i == 2 ? gfSpeed : 1)));
				if(beat % every == 0 && !char.specialAnim && !char.getAnimationName().startsWith('sing'))
					char.dance();
			}
			lastBeat = beat;
		}
		for (char in current)
			if(char.getAnimationName().startsWith('sing') && char.holdTimer > Conductor.stepCrochet * 0.0011 * char.singDuration)
			{
				char.dance();
				char.holdTimer = 0;
			}

		if(section != lastSection)
		{
			if(playing) bumpZoom += 0.015;
			lastSection = section;
		}
		lastPos = pos;
		moveCamera(section, forced, elapsed);
	}

	function oneShot(name:String, v1:String, v2:String)
	{
		var f1:Float = Std.parseFloat(v1);
		var f2:Float = Std.parseFloat(v2);
		switch(name)
		{
			case 'Hey!':
				var time:Float = (Math.isNaN(f2) || f2 <= 0) ? 0.6 : f2;
				var who:String = v1.toLowerCase().trim();
				if(who != 'bf' && who != 'boyfriend' && who != '0') hey(2, time);
				if(who != 'gf' && who != 'girlfriend' && who != '1') hey(1, time);
			case 'Play Animation':
				var index:Int = charIndex(v2, Math.isNaN(f2) ? 0 : (Math.round(f2) == 1 ? 1 : (Math.round(f2) == 2 ? 2 : 0)));
				var char:Character = current[index];
				if(char != null && char.hasAnimation(v1))
				{
					char.playAnim(v1, true);
					char.specialAnim = true;
				}
			case 'Add Camera Zoom':
				bumpZoom += Math.isNaN(f1) ? 0.015 : f1;
			case 'Screen Shake':
				var parts:Array<String> = v1.split(',');
				if(parts.length < 2) return;
				var duration:Float = Std.parseFloat(parts[0].trim());
				var intensity:Float = Std.parseFloat(parts[1].trim());
				if(duration > 0 && intensity != 0) cam.shake(intensity, duration);
			case 'Play Sound':
				FlxG.sound.play(Paths.sound(v1), Math.isNaN(f2) ? 1 : f2);
		}
	}

	// The grid covers the middle, so the focused character is kept beside it
	function moveCamera(section:Int, forced:Array<Float>, elapsed:Float)
	{
		var sec = PlayState.SONG.notes[section];
		var index:Int = 0;
		if(sec != null) index = sec.gfSection ? 2 : (sec.mustHitSection ? 1 : 0);

		var char:Character = current[index];
		var side:Float = index == 1 ? 1 : -1;
		if(forced != null) follow.setPosition(forced[0], forced[1]);
		else
		{
			var mid = char.getMidpoint();
			var offset:Array<Float> = [data.camera_opponent, data.camera_boyfriend, data.camera_girlfriend][index];
			if(offset == null) offset = [0, 0];
			var camX:Float = char.cameraPosition[0] * (index == 1 ? -1 : 1) + offset[0];
			follow.setPosition(mid.x + camX - side * 380 / zoom, mid.y - 60 + char.cameraPosition[1] + offset[1]);
			mid.put();
		}

		var speed:Float = data.camera_speed != null ? data.camera_speed : 1;
		var ratio:Float = snap ? 1 : 1 - Math.exp(-elapsed * 2.4 * speed);
		snap = false;
		cam.scroll.x = FlxMath.lerp(cam.scroll.x, follow.x - cam.width / 2, ratio);
		cam.scroll.y = FlxMath.lerp(cam.scroll.y, follow.y - cam.height / 2, ratio);
		bumpZoom *= Math.exp(-elapsed * 3.125);
		cam.zoom = zoom + bumpZoom;
	}

	// Static scenery of the built-in stages (their classes need PlayState, so they are not run here)
	function spr(image:String, x:Float, y:Float, scroll:Float = 1, scale:Float = 1, ?anim:String, flip:Bool = false)
	{
		if(!Paths.fileExists('images/$image.png', IMAGE)) return;
		var sprite:BGSprite = new BGSprite(image, x, y, scroll, scroll, anim != null ? [anim] : null, true);
		if(scale != 1)
		{
			sprite.scale.set(scale, scale);
			sprite.updateHitbox();
		}
		sprite.flipX = flip;
		if(image.startsWith('weeb/')) sprite.antialiasing = false;
		add(sprite);
	}

	function addVanillaBack()
	{
		switch(stageName)
		{
			case 'stage':
				spr('stageback', -600, -200, 0.9);
				spr('stagefront', -650, 600, 0.9, 1.1);
				spr('stage_light', -125, -100, 0.9, 1.1);
				spr('stage_light', 1225, -100, 0.9, 1.1, null, true);
				spr('stagecurtains', -500, -300, 1.3, 0.9);
			case 'spooky':
				spr('halloween_bg', -200, -100, 1, 1, 'halloweem bg0');
			case 'philly':
				spr('philly/sky', -100, 0, 0.1);
				spr('philly/city', -10, 0, 0.3, 0.85);
				spr('philly/behindTrain', -40, 50);
				spr('philly/street', -40, 50);
			case 'limo':
				spr('limo/limoSunset', -120, -50, 0.1);
				spr('limo/bgLimo', -150, 480, 0.4, 1, 'background limo pink');
			case 'mall':
				spr('christmas/bgWalls', -1000, -500, 0.2, 0.8);
				spr('christmas/upperBop', -240, -90, 0.33, 0.85, 'Upper Crowd Bob');
				spr('christmas/bgEscalator', -1100, -600, 0.3, 0.9);
				spr('christmas/christmasTree', 370, -250, 0.4);
				spr('christmas/fgSnow', -600, 700);
				spr('christmas/santa', -840, 150, 1, 1, 'santa idle in fear');
			case 'mallEvil':
				spr('christmas/evilBG', -400, -500, 0.2, 0.8);
				spr('christmas/evilTree', 300, -300, 0.2);
				spr('christmas/evilSnow', -200, 700);
			case 'school':
				spr('weeb/weebSky', 0, 0, 0.1, 6);
				spr('weeb/weebSchool', -200, 0, 0.6, 6);
				spr('weeb/weebStreet', -200, 0, 0.95, 6);
				spr('weeb/weebTreesBack', -30, 130, 0.9, 4.8);
			case 'schoolEvil':
				spr('weeb/animatedEvilSchool', 400, 200, 0.85, 6, 'background 2');
			case 'tank':
				spr('tankSky', -400, -400, 0);
				spr('tankMountains', -300, -20, 0.2, 1.2);
				spr('tankBuildings', -200, 0, 0.3, 1.1);
				spr('tankRuins', -200, 0, 0.35, 1.1);
				spr('tankGround', -420, -150, 1, 1.15);
			case 'phillyStreets':
				spr('phillyStreets/phillySkybox', -650, -375, 0.1, 0.65);
				spr('phillyStreets/phillySkyline', -545, -273, 0.2);
				spr('phillyStreets/phillyForegroundCity', 625, 94, 0.3);
				spr('phillyStreets/phillyConstruction', 1800, 364, 0.7);
				spr('phillyStreets/phillyHighwayLights', 284, 305);
				spr('phillyStreets/phillyHighway', 139, 209);
				spr('phillyStreets/phillyForeground', 88, 317);
		}
	}

	function addVanillaFront()
	{
		if(stageName != 'tank') return;
		spr('tank0', -500, 650, 1.7, 1, 'fg');
		spr('tank2', 450, 940, 1.5, 1, 'foreground');
		spr('tank5', 1620, 700, 1.5, 1, 'fg');
	}

	override function destroy()
	{
		follow.destroy();
		super.destroy();
	}
}
