extends RefCounted
## What's new, newest first, as players read it (the start menu's "What's
## new" window). Add an entry at the top for each update worth telling; its
## `id` must be new, so the window pops up once for everyone who hasn't
## seen it.

const ENTRIES := [
	{
		"id": "2026-12-26-qr",
		"date": "26 Dec 2026",
		"title": "Scan to join",
		"items": [
			"An online room now shows a QR code next to its code. Friends scan it with their phone camera, and the game opens straight into the room. No typing needed.",
		],
	},
	{
		"id": "2026-12-25-rooms",
		"date": "25 Dec 2026",
		"title": "Rooms for up to 6 players",
		"items": [
			"Create Online Game now opens a room: share the code, and up to 6 friends can join.",
			"Everyone gets their own colour (red, blue, green, orange, purple, teal), on their hands, buildings and the minimap.",
			"Pick a team number: players with the same number are allies, who never fight each other and win together. The host taps Start.",
			"New map, Big Island: built for the number of players, with the same corner for everyone and resources spread evenly. Games of 3 or more are played on it, and it's in the map list for 2 players too.",
			"Lose your last HQ (or give up) and you're out; the rest play on, and you can keep watching. If someone leaves mid-game, the others carry on without them.",
		],
	},
	{
		"id": "2026-11-29-smoother",
		"date": "29 Nov 2026",
		"title": "No more lag that sticks",
		"items": [
			"Fixed lag that could build on itself: after a slow moment the game tried to catch up on every step it had missed, which made it slower still, until something like zooming in let it recover. Now it catches up a little and moves on.",
			"The music and sounds go quiet when you switch to another tab or minimise the browser, and come back when you return.",
		],
	},
	{
		"id": "2026-11-27-pc",
		"date": "27 Nov 2026",
		"title": "Playing on a computer",
		"items": [
			"With a mouse, the campaign explains the mouse controls: left click to pick and give orders, drag a loop with the left button to select a group, hold the right button to move the camera, right click to unselect. Touch a screen and it switches back to the touch instructions.",
			"Keyboard shortcuts: A switches Attack mode on and off, H is Hold, and holding Shift queues orders. When you're using a mouse, the buttons show their keys.",
		],
	},
	{
		"id": "2026-11-22-big-battles",
		"date": "22 Nov 2026",
		"title": "Big battles, no lag",
		"items": [
			"Games with hundreds of hands run much smoother: hands now only look nearby for enemies and for who to make room for, so a 300-hand battle takes about a quarter of the work it did.",
			"The screen can be cut into at most 4 panes (the cutting tabs hide at 4). Lots of panes could run a phone or tablet out of graphics memory and crash the game.",
			"With 3 or more panes, edges are drawn a little less smoothly, to keep things quick.",
		],
	},
	{
		"id": "2026-11-22-attack",
		"date": "22 Nov 2026",
		"title": "Attacks carry on",
		"items": [
			"Hands sent to attack an enemy that falls before they get there no longer stop in their tracks: they carry on to where it was and fight whoever they meet.",
			"The sword is now an Attack mode switch: on (it shows ON), every move fights whatever it meets on the way; tap it again and your hands just walk.",
			"Campaign: after winning the final battle, only the Victory screen's buttons show.",
			"The full screen button matches the Settings button, and no longer disappears after going full screen and back to the menu.",
		],
	},
	{
		"id": "2026-11-22-fixes",
		"date": "22 Nov 2026",
		"title": "Smoother building",
		"items": [
			"Your own hands no longer block a building spot: lay it down and they step out of the way.",
			"The building panel stays on the side it opened on, instead of jumping across when \"(queued)\" appears.",
			"Campaign: double tapping a hand lights up all of its kind, and the Group button lights up when a step needs all your hands.",
			"Campaign: a factory counts wherever you build it (the circle is just the best spot).",
			"Campaign: in the raid (chapter 4) the map isn't dimmed, and an arrow shows the Group button for picking a few fighters.",
			"Campaign: arrows point at buildings from the side, so their health bars stay in view.",
			"Campaign chapter 6 lays out each lesson step by step: select your hands, send them far, press Hold on the way. For Queue, the circles appear (well apart) while you hold the button, and the spotlight steps aside.",
			"Arrows at buttons you keep pressed (Group, Queue) say Hold.",
			"Campaign chapter 4: no dimming while you train hands, so the building's menu is clear to use.",
			"Campaign chapter 5 ends by building a second HQ: the HQ option lights up in the hammer's menu, then an arrow shows a spot by far-away resources (there's a new stone pile in the middle of Training Island).",
		],
	},
	{
		"id": "2026-11-21-faster",
		"date": "21 Nov 2026",
		"title": "Faster start",
		"items": [
			"The game opens sooner: the music now downloads in the background after it starts, and fades in when it's ready.",
			"The music files are half the size, so the whole game is a smaller download.",
		],
	},
	{
		"id": "2026-11-21-campaign2",
		"date": "21 Nov 2026",
		"title": "A clearer campaign",
		"items": [
			"A spotlight: the screen dims except for what each step is about.",
			"When a new step starts, the camera glides over to it if you've wandered off.",
			"Moving, Hold and Queue lessons have marked circles to send your hands to (Queue: 1, then 2, then 3).",
			"Finish a step to move on: Skip only appears if you've been stuck for a minute.",
			"Back to Menu sits at the bottom left of the instructions, and asks before leaving, so you can't quit by accident.",
			"Selecting a group is clearer: your hands light up with a dashed loop to copy, and the instructions change once you're holding Group.",
			"Full screen on iPhone and iPad: if Safari can't do it, the button explains how to add the game to your home screen, which opens it full screen.",
		],
	},
	{
		"id": "2026-11-21-controls",
		"date": "21 Nov 2026",
		"title": "Easier controls",
		"items": [
			"Move the camera with one finger, like a map.",
			"New Group button (left, under Queue): keep a finger on it and draw a loop with another to select a group. On a computer, just drag a loop.",
			"Tap a selected hand again to let it go; tap another hand to pick just that one.",
			"All the buttons are in one column on the left: Build above the screen-cutting tab, Attack, Hold, Queue and Group below it. Your selected hands show in a row along the bottom, out of the way.",
			"Health bars go green, then yellow, then red, and get bigger when you zoom out, like the damage numbers.",
			"Stronger red and blue team colours, so it's easy to tell the sides apart.",
			"Online: if the game server is asleep, the game waits for it to wake up (up to a minute) instead of saying it can't reach it.",
			"The online server has moved to Singapore, for less lag in Asia.",
		],
	},
	{
		"id": "2026-11-20-campaign",
		"date": "20 Nov 2026",
		"title": "Campaign",
		"items": [
			"The tutorial is now a Campaign: seven short chapters on a small Training Island, from moving the camera to your first real battle.",
			"Arrows point at what each step is about, with pictures for the HQ, the rock-paper-scissors circle and the factories.",
			"Learn which factory takes which resource and makes which hand, and why building it right beside the resource matters.",
			"Only the buttons you've learned show, so there's less to get lost in. Each chapter ends with a Victory.",
			"Already know how to play? Open Campaign and tap Skip tutorial: battle!",
		],
	},
	{
		"id": "2026-11-18-world",
		"date": "18 Nov 2026",
		"title": "A livelier island",
		"items": [
			"New map colours.",
			"The sea fades from turquoise shallows to deep blue, with foam and waves rolling onto the beach.",
			"Beaches change width around the island, from narrow strips to wide sandy coves.",
			"Hillsides blend softly into the grass and hilltops.",
			"Grass tufts, flowers and bushes grow across the grassland.",
		],
	},
	{
		"id": "2026-11-18-lasso",
		"date": "18 Nov 2026",
		"title": "Smoother lasso",
		"items": [
			"The lasso stays a smooth curve even when a busy battle slows the game down.",
		],
	},
	{
		"id": "2026-11-12-queue",
		"date": "12 Nov 2026",
		"title": "Plan ahead",
		"items": [
			"Queue: keep a finger on the new 1-2-3 button (or hold Shift) and tap a few places: your hands walk to each in turn, then attack or gather. Hold cancels the plan.",
			"What's new: this window, so you can see what changed.",
		],
	},
	{
		"id": "2026-11-12-hills",
		"date": "12 Nov 2026",
		"title": "Hills, maps and polish",
		"items": [
			"Hills: some raised ground now has broad grassy hillsides you can walk up; the rest is cliff. Some hills have a second tier on top.",
			"Trees, resources and buildings can sit on hilltops.",
			"Three maps to choose from: Hand Island, Twin Lakes and Deep Woods.",
			"Play vs Computer: Easy, Normal or Hard.",
			"3, 2, 1, Fight! before every match.",
			"A minimap in the corner of every pane (turn it off in Settings). Tap it to look there.",
			"Hold button: hands stop and stand their ground.",
			"Surrender (the white flag), with a check first.",
			"Rematch or Quit to menu when a match ends. Online, your opponent is asked.",
			"Online games start together and no longer stutter on slow connections.",
			"Unselect with a two-finger tap, or right click on a computer.",
			"Cancel a building while it's going up (all back) or sell it (half back).",
			"New logo, Victory and Defeat signs, chunkier buttons, bolder damage numbers, softer shadows.",
		],
	},
	{
		"id": "2026-11-11-sound",
		"date": "11 Nov 2026",
		"title": "Sound and settings",
		"items": [
			"Music on the start screen and in battle.",
			"Your hands talk: they answer when picked, cheer orders, shout in fights.",
			"Building sounds when you lay down and finish a building.",
			"Settings (the gear): music and sound volumes.",
		],
	},
	{
		"id": "2026-11-11-online",
		"date": "11 Nov 2026",
		"title": "Play a friend",
		"items": [
			"Online play: create a game and share the 4-digit code, or join with your friend's.",
			"Tutorial mode to learn the basics.",
			"Build more HQs anywhere on the map.",
			"Install the game from your browser, and play full screen.",
		],
	},
	{
		"id": "2026-11-11-first",
		"date": "11 Nov 2026",
		"title": "The first battles",
		"items": [
			"Rock, paper and scissors hands that gather, build and fight.",
			"Cut the screen into panes to watch several places at once; merge them back.",
			"Lasso to select, double tap to pick every hand of a type.",
			"A computer opponent to beat.",
		],
	},
]


static func latest_id() -> String:
	return ENTRIES[0].id
