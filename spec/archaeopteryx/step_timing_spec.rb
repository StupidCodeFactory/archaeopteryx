require 'spec_helper'

RSpec.describe 'Step timing' do
  let(:sixteenth) { 60_000_000_000 / Archaeopteryx::Application.config.bpm / 4.0 }
  let(:track) { Archaeopteryx::Track.new(0) }

  def notes_of(bar: 1, &definition)
    clip = Archaeopteryx::Clip.new(:clip_name).tap { |new_clip| new_clip.load(&definition) }
    track.play(bar, clip, false)
    track.generate(bar)
  end

  def in_sixteenths(nanoseconds)
    (nanoseconds / sixteenth).round(3)
  end

  def starts_of(notes) = notes.map { |note| in_sixteenths(note.on_timestamp) }
  def lengths_of(notes) = notes.map { |note| in_sixteenths(note.duration) }

  describe 'the steps per bar' do
    it 'places 16 steps on the 16ths' do
      expect(starts_of(notes_of { note 'C4', 16, [1, 0, 1, 1] })).to eq([0, 2, 3])
    end

    it 'places 32 steps on the 32nds, each lasting one step' do
      notes = notes_of { note 'C4', 32, [1, 1, 0, 1] }

      expect([starts_of(notes), lengths_of(notes)]).to eq([[0, 0.5, 1.5], [0.5] * 3])
    end

    it 'places 12 steps on eighth note triplets' do
      expect(starts_of(notes_of { note 'C4', 12, [1] * 4 })).to eq([0, 1.333, 2.667, 4])
    end

    it 'places 8 steps on the 8ths, each still lasting a 16th' do
      notes = notes_of { note 'C4', 8, [1] * 8 }

      expect([starts_of(notes), lengths_of(notes)]).to eq([[0, 2, 4, 6, 8, 10, 12, 14], [1] * 8])
    end

    it 'keeps counting length: in 16ths' do
      expect(lengths_of(notes_of { note 'C4', 32, [1, 0, 0, 0, 0, 1], length: 2 })).to eq([2, 2])
    end

    it 'measures a gate to the next hit, across the bar line for the last one' do
      expect(lengths_of(notes_of { note 'C4', 8, [1, 0, 1], gate: 0.5 })).to eq([2, 6])
    end

    it 'spreads the chords of a modulation' do
      notes = notes_of do
        key 'C major'
        modulate to: 'G major', beat_resolution: 8, rhythm: [0, 1]
      end

      expect(starts_of(notes)).to eq([2] * 3)
    end

    [0, -16, nil, '16', Float::INFINITY].each do |invalid|
      it "refuses #{invalid.inspect} steps per bar when the clip loads" do
        expect { notes_of { note 'C4', invalid, [1] } }.to raise_error(ArgumentError, /steps per bar must be/)
      end
    end
  end

  describe 'swing:' do
    it 'delays every other step by a share of a step' do
      expect(starts_of(notes_of { note 'C4', 16, [1] * 4, swing: 0.25 })).to eq([0, 1.25, 2, 3.25])
    end

    it 'follows the step size' do
      expect(starts_of(notes_of { note 'C4', 8, [1] * 4, swing: 0.5 })).to eq([0, 3, 4, 7])
    end

    it 'releases a swung note before the same pitch plays again' do
      expect(lengths_of(notes_of { note 'C4', 16, [1] * 3, swing: 0.25 })).to eq([1, 0.583, 1])
    end

    it 'releases a swung note before the downbeat of the next bar' do
      following = Archaeopteryx::Clip.new(:following).tap { |clip| clip.load { note 'C4', 16, [1] } }
      track.play(2, following, false)

      expect(lengths_of(notes_of { note 'C4', 16, ([0] * 15) + [1], swing: 0.25 })).to eq([0.583])
    end

    [-0.1, 1, '0.2'].each do |invalid|
      it "refuses #{invalid.inspect}" do
        expect { notes_of { note 'C4', 16, [1], swing: invalid } }.to raise_error(ArgumentError, /swing: must be/)
      end
    end
  end

  describe 'shift:' do
    it 'moves every hit later, in 16ths' do
      expect(starts_of(notes_of { note 'C4', 16, [1, 1], shift: 0.1 })).to eq([0.1, 1.1])
    end

    it 'moves every hit earlier, the downbeat included' do
      expect(starts_of(notes_of { note 'C4', 16, [1, 1], shift: -0.1 })).to eq([-0.1, 0.9])
    end

    it 'applies to chords' do
      expect(starts_of(notes_of { key 'C major'; chord :I, 16, [1], shift: 0.5 })).to eq([0.5] * 3)
    end

    it 'refuses more than two 16ths either way' do
      expect { notes_of { note 'C4', 16, [1], shift: 2.5 } }.to raise_error(ArgumentError, /shift: must be/)
    end
  end

  describe 'a hit that lands within a tick of the same pitch' do
    it 'is still released after it starts' do
      notes = notes_of do
        note 'C4', 16, [1]
        note 'C4', 16, [1], shift: 0.1
      end

      expect(notes.map(&:duration)).to all(be_positive)
    end
  end
end
