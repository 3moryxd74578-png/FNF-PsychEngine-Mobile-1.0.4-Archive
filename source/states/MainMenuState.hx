package states;

import flixel.effects.FlxFlicker;
import objects.Character;
import states.editors.ChartingState;
import states.editors.MasterEditorMenu;
import options.OptionsState;

class MainMenuState extends MusicBeatState
{
	public static var psychEngineVersion:String = '1.0.4'; // This is also used for Discord RPC
	public static var curSelected:Int = 0;

	// [id, default label, color]
	var options:Array<Array<Dynamic>> = [
		['freeplay', 'PLAY', 0xFFFF3D7F],
		#if MODS_ALLOWED ['mods', 'MODS', 0xFF8E5CFF], #end
		['chart', 'CHART EDITOR', 0xFFFFC400],
		['options', 'OPTIONS', 0xFF00B8D9],
		['credits', 'CREDITS', 0xFF35C759]
		#if ACHIEVEMENTS_ALLOWED , ['achievements', 'AWARDS', 0xFFFF7A1A] #end
	];

	static inline var BAR_WIDTH:Int = 460;
	static inline var BAR_HEIGHT:Int = 80;
	static inline var SPACING:Int = 95;

	var bars:Array<FlxSprite> = [];
	var labels:Array<FlxText> = [];
	var bg:FlxSprite;
	var dancer:Character;
	var selectedSomethin:Bool = false;
	var timeNotMoving:Float = 0;

	static var showOutdatedWarning:Bool = true;

	override function create()
	{
		super.create();

		#if MODS_ALLOWED
		Mods.pushGlobalMods();
		#end
		Mods.loadTopMod();

		#if DISCORD_ALLOWED
		DiscordClient.changePresence("In the Menus", null);
		#end

		persistentUpdate = persistentDraw = true;

		bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.setGraphicSize(Std.int(FlxG.width * 1.1));
		bg.updateHitbox();
		bg.screenCenter();
		add(bg);

		dancer = new Character(0, 0, 'bf', true);
		dancer.x = FlxG.width - dancer.width - 140;
		dancer.y = FlxG.height - dancer.height - 60;
		add(dancer);

		curSelected = FlxMath.wrap(curSelected, 0, options.length - 1);

		var startY:Float = (FlxG.height - options.length * SPACING) / 2;
		for (i in 0...options.length)
		{
			var bar:FlxSprite = new FlxSprite(-BAR_WIDTH, startY + i * SPACING).makeGraphic(BAR_WIDTH, BAR_HEIGHT, FlxColor.WHITE);
			add(bar);
			bars.push(bar);

			var id:String = options[i][0];
			var label:FlxText = new FlxText(bar.x, bar.y + 20, BAR_WIDTH, Language.getPhrase('menu_$id', options[i][1]));
			label.setFormat(backend.Arabic.font(), 36, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			label.borderSize = 2;
			add(label);
			labels.push(label);
		}

		var psychVer:FlxText = new FlxText(12, FlxG.height - 28, 0, "Psych Engine v" + psychEngineVersion, 16);
		psychVer.setFormat(Paths.font("vcr.ttf"), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(psychVer);

		changeItem();

		#if ACHIEVEMENTS_ALLOWED
		var leDate = Date.now();
		if (leDate.getDay() == 5 && leDate.getHours() >= 18)
			Achievements.unlock('friday_night_play');

		#if MODS_ALLOWED
		Achievements.reloadList();
		#end
		#end

		#if CHECK_FOR_UPDATES
		if (showOutdatedWarning && ClientPrefs.data.checkForUpdates && substates.OutdatedSubState.updateVersion != psychEngineVersion) {
			persistentUpdate = false;
			showOutdatedWarning = false;
			openSubState(new substates.OutdatedSubState());
		}
		#end
	}

	override function update(elapsed:Float)
	{
		if (FlxG.sound.music != null)
		{
			Conductor.songPosition = FlxG.sound.music.time; // needed for beatHit
			if (FlxG.sound.music.volume < 0.8)
				FlxG.sound.music.volume = Math.min(FlxG.sound.music.volume + 0.5 * elapsed, 0.8);
		}

		var lerp:Float = Math.min(elapsed * 12, 1);
		var zoom:Float = FlxMath.lerp(FlxG.camera.zoom, 1, lerp * 0.5);
		FlxG.camera.zoom = zoom;

		if (!selectedSomethin)
		{
			for (i in 0...bars.length)
			{
				var picked:Bool = (i == curSelected);
				bars[i].x = FlxMath.lerp(bars[i].x, picked ? 90 : 30, lerp);
				var scale:Float = FlxMath.lerp(bars[i].scale.x, picked ? 1.1 : 1, lerp);
				bars[i].scale.set(scale, scale);
				labels[i].x = bars[i].x;
				labels[i].scale.set(scale, scale);
			}

			if (controls.UI_UP_P) changeItem(-1);
			if (controls.UI_DOWN_P) changeItem(1);

			var tapped:Int = -1;
			if (FlxG.mouse.justPressed)
			{
				FlxG.mouse.visible = true;
				timeNotMoving = 0;
				for (i in 0...bars.length)
					if (FlxG.mouse.overlaps(bars[i])) tapped = i;
			}
			else
			{
				timeNotMoving += elapsed;
				if (timeNotMoving > 2) FlxG.mouse.visible = false;
			}

			// first tap selects, second tap enters
			if (tapped != -1 && tapped != curSelected)
				changeItem(tapped - curSelected);
			else if (controls.ACCEPT || tapped != -1)
				confirm();
			else if (controls.BACK)
			{
				selectedSomethin = true;
				FlxG.sound.play(Paths.sound('cancelMenu'));
				MusicBeatState.switchState(new TitleState());
			}
			else if (controls.justPressed('debug_1'))
			{
				selectedSomethin = true;
				MusicBeatState.switchState(new MasterEditorMenu());
			}
		}

		super.update(elapsed);
	}

	override function beatHit()
	{
		super.beatHit();
		if (dancer != null) dancer.dance();
		if (ClientPrefs.data.camZooms) FlxG.camera.zoom = 1.015;
	}

	function changeItem(change:Int = 0)
	{
		curSelected = FlxMath.wrap(curSelected + change, 0, options.length - 1);
		FlxG.sound.play(Paths.sound('scrollMenu'));

		for (i in 0...bars.length)
		{
			var color:FlxColor = options[i][2];
			bars[i].color = color;
			bars[i].alpha = (i == curSelected) ? 1 : 0.6;
		}

		var target:FlxColor = options[curSelected][2];
		FlxTween.cancelTweensOf(bg);
		FlxTween.color(bg, 0.35, bg.color, target);
	}

	function confirm()
	{
		selectedSomethin = true;
		FlxG.mouse.visible = false;
		FlxG.sound.play(Paths.sound('confirmMenu'));
		if (ClientPrefs.data.flashing) FlxG.camera.flash(FlxColor.WHITE, 0.3);

		for (i in 0...bars.length)
		{
			if (i == curSelected) continue;
			FlxTween.tween(bars[i], {x: -BAR_WIDTH - 100}, 0.4, {ease: FlxEase.backIn});
			FlxTween.tween(labels[i], {x: -BAR_WIDTH - 100}, 0.4, {ease: FlxEase.backIn});
		}

		var option:String = options[curSelected][0];
		FlxFlicker.flicker(labels[curSelected], 0.8, 0.06, true);
		FlxFlicker.flicker(bars[curSelected], 0.8, 0.06, true, false, function(_) openOption(option));
	}

	function openOption(option:String)
	{
		switch (option)
		{
			case 'freeplay':
				MusicBeatState.switchState(new FreeplayState());
			#if MODS_ALLOWED
			case 'mods':
				MusicBeatState.switchState(new ModsMenuState());
			#end
			case 'chart':
				FlxG.sound.music.volume = 0;
				FreeplayState.destroyFreeplayVocals();
				LoadingState.loadAndSwitchState(new ChartingState(), false);
			#if ACHIEVEMENTS_ALLOWED
			case 'achievements':
				MusicBeatState.switchState(new AchievementsMenuState());
			#end
			case 'credits':
				MusicBeatState.switchState(new CreditsState());
			case 'options':
				MusicBeatState.switchState(new OptionsState());
				OptionsState.onPlayState = false;
				if (PlayState.SONG != null)
				{
					PlayState.SONG.arrowSkin = null;
					PlayState.SONG.splashSkin = null;
					PlayState.stageUI = 'normal';
				}
		}
	}
}
