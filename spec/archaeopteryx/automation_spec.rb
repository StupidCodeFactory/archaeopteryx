require 'spec_helper'

RSpec.describe 'Automation' do
  let(:sixteenth) { 60_000_000_000 / Archaeopteryx::Application.config.bpm / 4.0 }
  let(:track) { Archaeopteryx::Track.new(2) }

  def clip_with(&definition)
    Archaeopteryx::Clip.new(:automated).tap { |clip| clip.load(&definition) }
  end

  def events_of(bar: 1, bar_offset: 0, &definition)
    track.play(bar, clip_with(&definition), false, bar_offset)
    track.generate(bar)
  end

  def changes(events) = events.grep(Archaeopteryx::ControlChange)
  def messages(events) = changes(events).map(&:on)
  def values(events) = messages(events).map(&:last)
  def positions(events) = changes(events).map { |change| (change.on_timestamp / sixteenth).round(2) }

  describe 'cc' do
    it 'sends a control change on each step that has a value' do
      events = events_of { cc 74, [10, nil, 127, nil] }

      expect([messages(events), positions(events)]).to eq([[[0xB2, 74, 10], [0xB2, 74, 127]], [0, 2]])
    end

    it 'takes one value for the start of the bar' do
      expect(messages(events_of { cc 74, 64 })).to eq([[0xB2, 74, 64]])
    end

    it 'takes another step size and channel' do
      events = events_of { cc 74, [1, 2], resolution: 32, channel: 15 }

      expect([messages(events), positions(events)]).to eq([[[0xBF, 74, 1], [0xBF, 74, 2]], [0, 0.5]])
    end

    it 'keeps values inside the MIDI range' do
      expect(values(events_of { cc 1, [-5, 200.4] })).to eq([0, 127])
    end

    it 'draws a ramp across the bar' do
      expect(values(events_of { cc 74, ramp(0, 120, 4) })).to eq([0, 40, 80, 120])
    end

    it 'plays next to notes' do
      events = events_of do
        note 'C4', 16, [1], length: 4
        cc 74, 64
      end

      expect(events).to contain_exactly(an_instance_of(Archaeopteryx::Note), an_instance_of(Archaeopteryx::ControlChange))
    end

    it 'refuses a controller or channel outside the MIDI range when the clip loads' do
      expect { clip_with { cc 128, 1 } }.to raise_error(ArgumentError, /controller must be/)
      expect { clip_with { cc 1, 1, channel: 16 } }.to raise_error(ArgumentError, /channel must be/)
    end
  end

  describe 'sweep' do
    def bar_of_sweep(bar_offset)
      values(events_of(bar: bar_offset + 1, bar_offset:) { sweep 74, from: 0, to: 124, bars: 2 })
    end

    it 'carries on across the bars it lasts, then starts again' do
      expect([bar_of_sweep(0).minmax, bar_of_sweep(1).minmax, bar_of_sweep(2)]).to eq([[0, 60], [64, 124], bar_of_sweep(0)])
    end

    it 'only sends a value when it changes' do
      expect(values(events_of { sweep 74, from: 0, to: 3 })).to eq([0, 1, 2, 3])
    end
  end

  describe 'throw_send' do
    it 'opens the send one clock tick before the step and closes it two steps later' do
      events = events_of { throw_send 12, steps: [4], value: 110 }

      expect([messages(events).map { |message| message.drop(1) }, positions(events)]).to eq([[[12, 110], [12, 0]], [3.83, 6]])
    end

    it 'stays open between throws that overlap' do
      expect(values(events_of { throw_send 12, steps: [4, 5] })).to eq([127, 127, 0])
    end

    it 'closes before the bar ends' do
      expect(positions(events_of { throw_send 12, steps: [15] }).last).to be_between(15, 16).exclusive
    end
  end

  describe 'humanize' do
    def humanized(**options)
      events_of do
        humanize(**options)
        note 'C4', 16, [1] * 16, velocity: [100]
      end
    end

    it 'varies each velocity within the range' do
      expect(humanized(velocity: 6, seed: 7).map(&:velocity)).to all(be_between(94, 106)).and(satisfy { |all| all.uniq.size > 1 })
    end

    it 'moves each note by a few milliseconds, never before the bar' do
      straight = events_of { note 'C4', 16, [1] * 16 }.map(&:on_timestamp)
      moved = humanized(timing: 2, seed: 7).map(&:on_timestamp)

      expect(moved.zip(straight).map { |on, step| on - step }).to all(be_between(-2_000_000, 2_000_000))
      expect(moved).to all(be >= 0)
    end

    it 'is forgotten when the clip file is reloaded without it' do
      clip = clip_with { humanize velocity: 20 }
      clip.load { note 'C4', 16, [1] * 16 }
      track.play(1, clip, false)

      expect(track.generate(1).map(&:velocity)).to all(eq(90))
    end
  end

  describe 'lanes that move over song bars' do
    let(:live) { Archaeopteryx::Live.new }

    after do
      [Archaeopteryx::Automation, Archaeopteryx::Instrument, Archaeopteryx::Clip]
        .each { |type| type.instance_variable_get(:@registry).delete(:scene) }
    end

    def scene(**options, &definition)
      Archaeopteryx::Automation.register(:scene, **options, &definition)
    end

    def events_in(bar) = changes(live.generate_beats(bar:))

    it 'holds a value, sending it once per bar' do
      scene do
        lane :verb, cc: 22, channel: 2
        move :verb, 901..902, 118
      end

      expect((900..903).map { |bar| messages(events_in(bar)) }).to eq([[], [[0xB2, 22, 118]], [[0xB2, 22, 118]], []])
    end

    it 'ramps from the first 16th of its first bar to the last 16th of its last bar' do
      scene do
        lane :verb, cc: 22, channel: 2
        move :verb, 901..904, 120 => 0
      end

      expect([values(events_in(901)).first, values(events_in(904)).last]).to eq([120, 0])
    end

    it 'starts slowly with a curve above 1' do
      scene do
        lane :straight, cc: 1, channel: 0
        lane :curved, cc: 2, channel: 0
        move :straight, 901, 0 => 120
        move :curved, 901, 0 => 120, curve: 3
      end
      at_half = ->(number) { events_in(901).select { |change| change.number == number && change.on_timestamp <= 8 * sixteenth }.last.on.last }

      expect(at_half.call(2)).to be < at_half.call(1)
    end

    it 'lets the last move win when two cover the same bar of a lane' do
      scene do
        lane :verb, cc: 22, channel: 2
        move :verb, 901..904, 10
        move :verb, 902, 99
      end

      expect((901..903).map { |bar| values(events_in(bar)) }).to eq([[10], [99], [10]])
    end

    it 'replaces what clips send to a lane only while it moves' do
      Archaeopteryx::Clip.register(:scene) do
        cc 22, 5
        cc 23, 6
      end
      Archaeopteryx::Instrument.register(:scene, 2) { play 901..902, :scene }
      scene do
        lane :verb, cc: 22, channel: 2
        move :verb, 901, 118
      end

      expect([901, 902].map { |bar| messages(events_in(bar)) })
        .to contain_exactly(contain_exactly([0xB2, 23, 6], [0xB2, 22, 118]), contain_exactly([0xB2, 22, 5], [0xB2, 23, 6]))
    end

    it 'sends to its own output' do
      port = instance_double(RCoreMidi::Destination)
      allow(RCoreMidi::Destination).to receive(:named).with('Port 1').and_return(port)
      scene(output: 'Port 1') do
        lane :verb, cc: 22, channel: 2
        move :verb, 901, 118
      end

      expect(events_in(901)).to contain_exactly(have_attributes(destination: port))
    end

    it 'keeps the previous moves when the edited file is broken' do
      scene do
        lane :verb, cc: 22, channel: 2
        move :verb, 901, 118
      end

      expect { scene { move :nowhere, 901, 1 } }.to raise_error(ArgumentError, /:nowhere is not a lane/)
      expect(values(events_in(901))).to eq([118])
    end
  end

  describe 'a control change on the first clock tick of a bar' do
    let(:client) { Archaeopteryx::Client.new('automation_spec') }
    let(:sent) { [] }

    before do
      client.midi_out = instance_double(RCoreMidi::Destination)
      change = Archaeopteryx::ControlChange.new(22, 118, 0, 2)
      allow(client).to receive(:live).and_return(instance_double(Archaeopteryx::Live, generate_beats: [change]))
      allow(client).to receive(:send_packets) { |_destination, notes, _time| sent.concat(notes) }
      allow(client).to receive(:silence)
    end

    after { client.dispose }

    def tick(*numbers)
      numbers.each { |number| client.on_tick(number, 1_000_000_000 + (number * 500_000)) }
    end

    it 'is sent when the song starts, in each following bar, and after a jump' do
      client.on_start(1_000_000_000)
      counts = [[0], (1..96).to_a, [960]].map { |numbers| tick(*numbers).then { sent.size } }

      expect(counts).to eq([1, 2, 3])
    end

    it 'is sent when the song continues from a bar line' do
      client.on_continue
      tick(960)

      expect(sent).to contain_exactly(have_attributes(on: [0xB2, 22, 118]))
    end
  end
end
