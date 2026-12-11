Space Battles, test flight one
==============================

An audio space combat game. You sit in a fighter in open space. One enemy
ship flies around you. You find it by ear, turn until it is in front of
you, and shoot it down. Then the next one comes, a little faster and
smarter. Wear headphones: the sound is binaural, so you hear the enemy
left or right, in front or behind, above or below, near or far.

(The name is temporary.)


Starting it
-----------

With Nix (builds everything, about 60 MB download the first time):

  nix run /home/chase/src/space-battles

Or from the folder (fetches Steam Audio once, then starts):

  /home/chase/src/space-battles/run.sh


Keyboard
--------

  Arrow keys     turn. Up raises the nose, Down lowers it.
  A, Z           faster, slower (Page Up and Page Down work too)
  Space          fire (hold to keep firing)
  S              say shields
  D              say where the enemy is
  C              say the score
  T              say the speed
  F1 or H        say the help
  V              speech off or on
  Escape         pause. In the pause: Escape again goes on, Q quits.
  Enter          after the game is over: fly again


Controllers (PlayStation DualSense or Xbox)
-------------------------------------------

  Left stick           turn. Push forward to raise the nose.
  Right stick up/down  faster, slower (the d-pad up and down too)
  Right trigger        fire. The bottom button fires too
                       (Cross on PlayStation, A on Xbox).
  Top button           say shields (Triangle, Y)
  Left button          say where the enemy is (Square, X)
  Right button         say the score (Circle, B). In the pause: quit.
  D-pad right          say the speed
  Start (Options)      pause, and go on
  Back (Create, View)  say the help
  The controller rumbles when you fire, hit, are hit, and at explosions.


What you hear
-------------

- Your engine: a low rumble, and a thrust sound that rises with speed.
- Turning: a thruster hiss from the side you turn towards.
- The enemy: a pulsing engine, placed in 3D around you.
- A soft ticking when the enemy is nearly in front of you. It ticks
  faster the closer you are to it. A two tone chime and a fast high
  ticking mean it is locked: fire.
- Hits on the enemy sound at the enemy. Three hits and it explodes.
- Enemy shots: a crack where it fires, then a hiss that flies at you.
  A miss whizzes past you. A hit is a shield flare and a bang on the
  side it came from. Shields come back slowly after four seconds.
  Below 30 percent, a warning beeps.
- At zero shields the game is over.

Speech is kept short: the start, shield level after a hit, enemy
destroyed with the score, game over, and whatever you ask for.


Tests
-----

  tests/run-tests.sh [OUT_DIR]

1. The controls, with made-up key and controller events.
2. A scripted flight in a private sound system (a PipeWire of its own
   with no sound cards; nothing is played aloud): a test noise and the
   enemy engine placed left, right, front, behind, above and below; a
   fight with three hits and an explosion; two hits on you and one miss
   that flies past. tests/analyse.py measures the recording.
3. A typical 50 second fight flown by a robot pilot, on a hidden
   display, with speech, also recorded privately.


How it is made
--------------

- Godot 4 (GDScript). The project is in game/.
- Steam Audio (Valve) through the godot-steam-audio extension, for the
  HRTF: every 3D sound is encoded to third order ambisonics and decoded
  binaurally. Its files are fetched by tools/get-steam-audio.sh or by the
  flake, and are not kept in the repository.
- Godot's own distance fading and a gentle dulling of far sounds.
- Speech: Godot's text to speech, which uses speech-dispatcher.
- Sounds: see CREDITS.txt. tools/make_sounds.py rebuilds them from the
  downloaded packs.

Known quirk: the very first import of the project ends in a crash of the
Godot editor after the import is finished, because of the Steam Audio
extension. The second import is clean. run.sh and the flake do both.
