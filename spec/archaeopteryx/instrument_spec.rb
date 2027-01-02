require 'spec_helper'

RSpec.describe Archaeopteryx::Instrument do

  subject do
    described_class.new(:instrument_name, 0) do
      play 1, :drum
    end
  end

  before do
    Archaeopteryx::Clip.register(:drum) do
      note 'E5', 16, [1, 0, 0, 0] * 4
    end
  end

  it_behaves_like 'registrable', [:instrument_name, :midi_channel]

  let(:bar)    { 1 }
  let(:clip)   { instance_double(Archaeopteryx::Clip, add_observer: nil) }
  let(:track)  { instance_double(Archaeopteryx::Track) }

  describe 'playing a bar range' do
    subject do
      described_class.new(:instrument_name, 0) do
        play 1..4, :drum
      end.tap(&:load)
    end

    it 'plays every bar of the range, the last one included' do
      expect((1..4).map { |bar| subject.generate_bar(bar) }).to all(be_any)
    end

    it 'picks up a clip file reloaded after it started playing it' do
      subject
      Archaeopteryx::Clip.register(:drum) { note 'G5', 16, [1] }

      expect(subject.generate_bar(1).map { |note| note.on[1] }).to eq([79])
    end
  end

  describe 're-registering an edited instrument file' do
    let(:registered) { described_class[:edited] }

    before do
      Archaeopteryx::Clip.register(:snare) { note 'D5', 16, [1] }
      described_class.register(:edited, 0) { play 1..3, :drum }
    end

    after { described_class.instance_variable_get(:@registry).delete(:edited) }

    def pitches(bar)
      registered.generate_bar(bar).map { |note| note.on[1] }
    end

    it 'plays the new schedule' do
      described_class.register(:edited, 0) { play 1..2, :snare }

      expect([pitches(1), pitches(2)]).to all(eq([74]))
    end

    it 'plays the clip at its new length' do
      described_class.register(:edited, 0) { play 1, :drum, length: 0.5 }
      halved = registered.generate_bar(1).map(&:duration)
      described_class.register(:edited, 0) { play 1, :drum }

      expect(registered.generate_bar(1).map(&:duration)).to eq(halved.map { |duration| duration * 2 })
    end

    it 'silences bars the new schedule drops' do
      described_class.register(:edited, 0) { play 1, :snare }

      expect(registered.generate_bar(3)).to be_empty
    end

    it 'sends on the new channel' do
      described_class.register(:edited, 5) { play 1, :drum }

      expect(registered.generate_bar(1)).to all(have_attributes(channel: 5))
    end

    it 'sends to the new output' do
      port = instance_double(RCoreMidi::Destination)
      allow(RCoreMidi::Destination).to receive(:named).with('Port 2').and_return(port)

      described_class.register(:edited, 0, output: 'Port 2') { play 1, :drum }

      expect(registered.generate_bar(1)).to all(have_attributes(destination: port))
    end

    it 'keeps the previous schedule when the new definition raises' do
      expect { described_class.register(:edited, 7) { play 1, :missing } }.to raise_error(ArgumentError)

      expect(pitches(3)).to eq([76] * 4)
    end

    it 'keeps the previous schedule when the new output does not exist' do
      allow(RCoreMidi::Destination).to receive(:named).with('Nowhere').and_raise(ArgumentError)

      expect { described_class.register(:edited, 0, output: 'Nowhere') { play 1, :snare } }
        .to raise_error(ArgumentError)

      expect(pitches(1)).to eq([76] * 4)
    end

    it 'replays the latest definition when one of its clips reloads' do
      described_class.register(:edited, 0) { play 1, :snare }
      Archaeopteryx::Clip.register(:snare) { note 'A5', 16, [1] }

      expect([pitches(1), registered.generate_bar(2)]).to eq([[81], []])
    end
  end

  describe 'sending to its own output' do
    let(:port) { instance_double(RCoreMidi::Destination) }

    before { allow(RCoreMidi::Destination).to receive(:named).with('Port 1').and_return(port) }
    after { described_class.instance_variable_get(:@registry).delete(:modular) }

    it 'tags every note it plays with its output' do
      described_class.register(:modular, 9, output: 'Port 1') { play 1, :drum }

      expect(described_class[:modular].generate_bar(1)).to all(have_attributes(destination: port))
    end

    it 'leaves notes without an output when it has none' do
      expect(subject.tap(&:load).generate_bar(1)).to all(have_attributes(destination: nil))
    end
  end

  describe 'public API' do
    before do
      allow(subject).to receive(:track).and_return(track)
      allow(Archaeopteryx::Clip).to receive(:[]).with(:drum).and_return(clip)
    end

    describe '#play'  do

      it 'adds a clip to the instrument track' do
        expect(track).to receive(:play).with(bar, clip, false, 0, length: 1)

        subject.play(bar, :drum)
      end

      it 'tells the track how far into a bar range each bar is' do
        expect(track).to receive(:play).with(5, clip, false, 0, length: 1).ordered
        expect(track).to receive(:play).with(6, clip, false, 1, length: 1).ordered
        expect(track).to receive(:play).with(7, clip, false, 2, length: 1).ordered

        subject.play(5..7, :drum)
      end
    end

    describe '#generate_bar' do
      it "generates the current bar for the instrument's track" do
        expect(track).to receive(:generate).with(bar).and_return([])

        subject.generate_bar(bar)
      end
    end
  end
end
