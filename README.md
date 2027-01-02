# Archaeopteryx

Live coding MIDI in Ruby. You write clips (rhythmic and melodic patterns) and
instruments (which clip plays on which bar, on which MIDI channel) as plain
Ruby files. Then you start a session that follows an external MIDI clock from
your DAW or drum machine. Edit a file while it plays and the change is heard
from the next bar Archaeopteryx prepares, one beat ahead of the bar.

Archaeopteryx is built on [rcoremidi](https://github.com/StupidCodeFactory/rcoremidi),
a C extension for macOS CoreMIDI. rcoremidi receives the clock and schedules
timestamped notes. Archaeopteryx decides which notes to play and when.

## Requirements

- macOS. rcoremidi wraps CoreMIDI, so it does not build anywhere else.
- Ruby 3.2 or later.
- A MIDI clock source and a synth listening on a MIDI port. The IAC Driver
  (Audio MIDI Setup > MIDI Studio > IAC Driver > "Device is online") gives
  you a virtual bus between Archaeopteryx and your DAW.

## Install

```bash
gem install archaeopteryx
```

This also installs rcoremidi (the CoreMIDI driver) and
[musicalism](https://github.com/StupidCodeFactory/musicalism) (keys and chords).
`arcx new` writes a Gemfile for the generated set, so `bundle install` inside it
is enough.

To work on Archaeopteryx itself, check out `rcoremidi` and `musicalism` next to
this repository, or set `RCOREMIDI_PATH` and `MUSICALISM_PATH`. Then compile
the driver and run the specs:

```bash
(cd ../rcoremidi && bundle install && bundle exec rake compile)
bundle install
bundle exec rake spec
```

## Quickstart

```bash
arcx new my_set        # app skeleton; MIDI in/out default to IAC Driver Bus 1
cd my_set && bundle install
arcx connections       # list MIDI inputs and outputs with their unique IDs
arcx generate clip drum
arcx generate instrument bass --midi-channel 1   # channel defaults to 0
arcx start             # wait for the clock (add -d to run in the background)
arcx status            # in another shell: is the session running?
arcx stop
```

`arcx new` creates `clips/`, `instruments/`, `config/application.rb` and
`config/connections.yml`. `connections.yml` names the client and the unique IDs
of its MIDI input (the clock) and output (the notes). Edit it with IDs from
`arcx connections` to use other ports.

Archaeopteryx follows the clock and does not send one. Press play in the DAW
(sending MIDI clock to the input port), and the session plays bar 1 from the
DAW's Start. It also handles Stop and Continue. The tempo is measured from the
clock, and `config.bpm` (default 120) is the fallback before the first clocks
arrive.

### A clip

```ruby
# clips/progression.rb
Archaeopteryx::Clip.register :progression do
  key 'A minor'

  note 'E5', 16, [1, 0, 0, 0] * 4                  # a pitch, 16 steps per bar
  note 1, 16, [0.9, 0, 0.3, 0] * 4                 # scale degree 1 of the key
  chord :iv, 16, [1, 0, 0, 0, 0, 0, 0, 0] * 2, inversion: 1
end
```

The second argument is the number of steps per bar: 16 for 16ths, 32 for
32nds, 12 for 8th note triplets, 24 for 16th triplets.

Each step is the probability that the note plays, from 0.0 to 1.0. Probability
only applies when the instrument enables it (see below). Otherwise any value
above 0 plays.

Notes last one 16th, or one step when steps are shorter than that, unless you
give a length, counted in 16ths, or a gate:

```ruby
note 'A1', 16, bass, length: 2                      # every note lasts an 8th
note 'A1', 16, bass, length: [2, 0.5]               # one length per step, wrapping
note 'A1', 16, hat,  length: 0.2..0.85              # a random length for each note
note 'A1', 16, hat,  length: ->(step) { walker.at(step) } # your own code
note 'A1', 16, bass, gate: 0.6                      # 60% of the gap before the next hit
note 'A1', 16, bass, gate: :legato                  # held until the next hit
```

`chord` takes `length:` and `gate:` too, and `gate:` accepts the same lists,
ranges and code. The gate looks at the next hit of the same `note` or `chord`
line. For the last hit of a bar, that is the first hit of the line in the next
bar. A note longer than a 16th is released one clock tick before its pitch
plays again on the same instrument, so its note-off never cuts the new note.
Pitches that a later bar takes from `follow` are not known ahead, so they are
not part of that check. The longest note is 64 bars.

Two more options move the hits off the grid, on `note` and `chord`:

```ruby
note 'F#2', 16, hat, swing: 0.2     # every other step is late by 20% of a step (0.33 is a triplet)
note 'D2', 16, snare, shift: 0.1    # every hit is late by a tenth of a 16th (negative is early)
```

`modulate` plays one voice-led chord per bar, taking you to another key
through a pivot chord:

```ruby
Archaeopteryx::Clip.register :pads do
  key 'C major'
  modulate to: 'G major', via: :vi, rhythm: [1, 0, 1, 0] * 4
end
```

### An instrument

```ruby
# instruments/keys.rb
Archaeopteryx::Instrument.register :keys, 0 do   # MIDI channel 1
  play 1..8, :progression           # bars 1 to 8
  play 9..16, :pads, true           # true enables the step probabilities
  play 17..24, :progression, length: 0.5   # every note at half its length
end
```

Save either file while the session runs, and it is reloaded in place. The
next bar to be prepared uses the new version. If a file is broken, the error is
logged and the previous version of its clip or instrument keeps playing. If a
clip fails while a bar is generated, only the instrument playing it is silent
for that bar.

### Grooves

A groove moves swing, velocity and note length along three independent walkers
on an infinity curve (a lemniscate), so the feel drifts instead of repeating:

```ruby
Archaeopteryx::Groove.register :hat,
                               swing: 0.02..0.1,      # delay of every other step, as a share of a step
                               velocity: 0.8..1.0,    # multiplies the velocity
                               length: 0.3..0.8,      # note length, in steps
                               laps: { swing: 13, velocity: 8, length: 5 } # bars per lap of the curve

Archaeopteryx::Clip.register :hats do
  note 'F#2', 16, [1] * 16, groove: :hat
end
```

`phases:` sets where each walker starts, in radians. Hits lean toward
`swing_point:` (an angle on the curve, 0 is the top of the ranges) by `bias:`
(0 to 1), scatter by `spread:`, and get jitter from two smaller curves scaled
by `jitter:` and 1/phi. `pull:` pushes or drags each hit by up to that many
clock ticks. A `length:` or `gate:` on the note wins over the groove's length.

### Evolving patterns

`evolve:` lets a line vary its own pattern as the song plays:

```ruby
note 'A1', 16, bass, evolve: { every: 4, drift: 0.25 }
```

Every 4 bars it tries one small change: move a hit to the next step, add one or
drop one. The change is kept, and the next one builds on it, only if at most a
quarter of the steps differ from what you wrote and the number of hits stays
within 25% (or one hit). Steps on the beat never change. The same `seed:`
(default 1) gives the same evolution, so saving the file does not restart it.

### Effects and automation

Control changes are written like notes. Values go from 0 to 127:

```ruby
Archaeopteryx::Clip.register :skank do
  note 'A3', 16, [0, 0, 0, 0, 1, 0, 0, 0] * 2
  cc 74, [20, nil, 80, nil]                        # one value per 16th, nil sends nothing
  cc 74, ramp(0, 127), channel: 2                  # a ramp over the bar, on another channel
  sweep 71, from: 10, to: 110, bars: 8, curve: 2   # over 8 bars, slow start
  throw_send 20, steps: [4, 12], value: 110        # open a send for a hit, close it two 16ths later
  humanize velocity: 6, timing: 3                  # random velocity, and milliseconds, either way
end
```

An automation moves lanes over the song, whatever the clips play:

```ruby
# clips/intro_fx.rb
Archaeopteryx::Automation.register :intro do       # output: 'Port 1' picks another MIDI output
  lane :verb, cc: 22, channel: 2
  move :verb, 1..4, 118                            # hold
  move :verb, 5..22, 118 => 10, curve: 0.7         # ramp
  move :verb, :drop, 0                             # over a whole section (see below)
end
```

While a lane moves, control changes that clips send to the same controller and
channel are left out. When two moves cover the same bar, the last one wins.

### Sections

Name the parts of the song once, and use the names instead of bar numbers:

```ruby
# clips/_song.rb
Archaeopteryx::Song.arrange do
  section :intro, 24    # bars
  section :drop, 32
  section :outro        # the last section can go on without an end
end

# instruments/drums.rb
Archaeopteryx::Instrument.register :drums, 1 do
  play :intro, :kick, bars: 13.., fade_in: 8       # from bar 13 of the intro
  play :drop, :kick
  play :outro, :kick, fade_in: 2
end
```

Fades start or end at 70% of the velocity. `fade_floor:` changes that, and
`fade_out:` fades before the end. Saving the arrangement moves every instrument
and automation that uses it. In a clip, `each_bar` says where the song is:

```ruby
Archaeopteryx::Clip.register :snare do
  each_bar do |song|
    note 'D2', 16, song.last_bar? ? [1] * 16 : [0, 0, 0, 0, 1, 0, 0, 0] * 2
    cc 74, 127 * song.progress if song.in?(:intro)
  end
end
```

`song` also has `section`, `bar` (from 1, in the section), `bars`, `song_bar`
and `first_bar?`.

## How it works

`Archaeopteryx::Client` subclasses `RCoreMidi::Client` and overrides its clock
hooks (`on_start`, `on_tick`, `on_stop`, `on_continue`). One beat before each
bar, it asks every instrument for that bar's notes. It turns them into clock
positions and sends each note a few ticks ahead with
`send_packets`, timed from the measured tick period. See
[MIDI_FLOW_DIAGRAM.md](MIDI_FLOW_DIAGRAM.md) for the full path, and
`script/clock_lab` for a tool that checks note timing against a clock.

## History

This project started from [Giles Bowkett's archaeopteryx](https://github.com/gilesbowkett/archaeopteryx)
(2008), a probabilistic MIDI step sequencer and collection of music hacks in
Ruby. This repository began as a 2008 fork of it. Its probabilistic step
sequencing inspired the clips here.

The live coding layer was then written inside the rcoremidi gem (from 2010)
and moved here when rcoremidi became a driver-only gem. Both histories are
preserved in this repository. The original archaeopteryx code, with Giles
Bowkett's MIT license (`mit_license.txt`), is in the commits before the merge
of the rcoremidi history. You can browse it with
`git show 6fec6b9:mit_license.txt` or `git log -- README`.

## License

MIT, see [LICENSE](LICENSE). The original archaeopteryx code in this
repository's history keeps its own MIT license (Copyright 2008 Giles Bowkett
and contributors).
