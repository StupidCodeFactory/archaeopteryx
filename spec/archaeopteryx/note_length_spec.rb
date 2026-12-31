require 'spec_helper'

RSpec.describe 'Note length' do
  let(:sixteenth) { 60_000_000_000 / Archaeopteryx::Application.config.bpm / 4.0 }
  let(:one_tick) { 1 / 6.0 }
  let(:track) { Archaeopteryx::Track.new(0) }

  def clip_with(&definition)
    Archaeopteryx::Clip.new(:clip_name).tap { |clip| clip.load(&definition) }
  end

  def lengths_of(notes)
    notes.map { |note| ((note.off_timestamp - note.on_timestamp) / sixteenth).round(3) }
  end

  def lengths_played(bar: 1, enable_probability: false, scale: 1, &definition)
    track.play(bar, clip_with(&definition), enable_probability, length: scale)
    lengths_of(track.generate(bar))
  end

  def ending_before(steps)
    (steps - one_tick).round(3)
  end

  it 'is one sixteenth by default' do
    expect(lengths_played { note 'A1', 16, [1] * 16 }).to all(eq(1))
  end

  describe 'length:' do
    it 'takes one length for every step' do
      expect(lengths_played { note 'A1', 16, [1, 0, 0, 0] * 4, length: 2.5 }).to eq([2.5] * 4)
    end

    it 'reads a list by step, wrapping when it is shorter' do
      expect(lengths_played { note 'A1', 16, [1, 0, 0, 1, 1, 0], length: [0.5, 2, 0.25] }).to eq([0.5, 0.5, 2])
    end

    it 'draws each step from a range' do
      lengths = lengths_played { note 'A1', 16, [1] * 16, length: 0.2..0.85 }

      expect(lengths).to all(be_between(0.2, 0.85))
      expect(lengths.uniq).to have_attributes(size: be > 1)
    end

    it 'asks code for the length of each step played' do
      expect(lengths_played { note 'A1', 16, [1, 0, 0, 0] * 2, length: ->(step) { step.zero? ? 3 : 0.5 } }).to eq([3, 0.5])
    end

    it 'keeps the note-off after the note-on when code returns zero or less' do
      expect(lengths_played { note 'A1', 16, [1, 0, 1], length: ->(step) { -step } }).to all(be > 0)
    end

    it 'keeps an endless length from code finite' do
      expect(lengths_played { note 'A1', 16, [1], length: ->(_step) { Float::INFINITY } }).to eq([1024])
    end

    it 'applies to every pitch of a chord' do
      expect(lengths_played { key 'C major'; chord :I, 16, [1], length: 8 }).to eq([8] * 3)
    end

    [0, -1, Float::INFINITY, [], [1, nil], (0..1), (2..1), (1...1), (1..), '2', :legato].each do |invalid|
      it "refuses #{invalid.inspect} when the clip loads" do
        expect { clip_with { note 'A1', 16, [1], length: invalid } }.to raise_error(ArgumentError, /length: must be/)
      end
    end
  end

  describe 'gate:' do
    it 'is a share of the gap before the next hit, across the bar line for the last one' do
      expect(lengths_played { note 'A1', 16, [0, 0, 1, 0, 1, 0, 0, 0, 1], gate: 0.5 }).to eq([1, 2, 5])
    end

    it 'holds a legato note until just before the next hit' do
      track.play(2, clip_with { note 'A1', 16, [1] }, false)

      expect(lengths_played { note 'A1', 16, [1, 0, 0, 0, 1], gate: :legato }).to eq([ending_before(4), ending_before(12)])
    end

    it 'measures the gap to the hits that probability lets through' do
      allow(SecureRandom).to receive(:random_number).and_return(0.5)

      expect(lengths_played(enable_probability: true) { note 'A1', 16, [1, 0, 0.1, 0, 1], gate: 0.5 }).to eq([2, 6])
    end

    it 'takes a list, a range or code like length does' do
      expect(lengths_played { note 'A1', 16, [1, 0, 0, 0] * 4, gate: [0.25] }).to eq([1] * 4)
      expect(lengths_played { note 'A1', 16, [1, 0, 0, 0] * 4, gate: ->(_step) { 0.5 } }).to eq([2] * 4)
      expect(lengths_played { note 'A1', 16, [1, 0, 0, 0] * 4, gate: 0.25..0.5 }).to all(be_between(1, 2))
    end

    it 'refuses an invalid gate when the clip loads' do
      expect { clip_with { note 'A1', 16, [1], gate: :staccato } }.to raise_error(ArgumentError, /gate: must be/)
    end

    it 'cannot be combined with length' do
      expect { clip_with { note 'A1', 16, [1], gate: 1, length: 1 } }
        .to raise_error(ArgumentError, 'give a note either length: or gate:, not both')
    end
  end

  describe 'a long note followed by the same pitch' do
    it 'ends just before the next hit, so its note-off does not cut it' do
      expect(lengths_played { note 'A1', 16, [1, 0, 0, 0, 1], length: 6 }).to eq([ending_before(4), 6])
    end

    it 'ends just before a hit written on another line' do
      lengths = lengths_played do
        note 'A1', 16, [1], length: 6
        note 'A1', 16, [0, 0, 1]
      end

      expect(lengths).to eq([ending_before(2), 1])
    end

    it 'ends just before the first hit of a later bar' do
      track.play(3, clip_with { note 'A1', 16, [0, 0, 1] }, false)

      expect(lengths_played { note 'A1', 16, [1], length: 64 }).to eq([ending_before(34)])
    end

    it 'rings through other pitches and empty bars' do
      track.play(2, clip_with { note 'B1', 16, [1] }, false)

      expect(lengths_played { note 'A1', 16, [1], length: 64 }).to eq([64])
    end
  end

  describe 'scaling a clip from the instrument' do
    after { Archaeopteryx::Clip.instance_variable_get(:@registry).delete(:bass) }

    def bar_of_bass(**options, &definition)
      Archaeopteryx::Clip.register(:bass, &definition)
      instrument = Archaeopteryx::Instrument.new(:keys, 0) { play 1..2, :bass, **options }
      instrument.load
      lengths_of(instrument.generate_bar(2))
    end

    it 'multiplies default, given and gated lengths' do
      lengths = bar_of_bass(length: 0.5) do
        note 'A1', 16, [1]
        note 'B1', 16, [1], length: 3
        note 'C2', 16, [1], gate: 0.5
      end

      expect(lengths).to eq([0.5, 1.5, 4])
    end

    it 'scales the chords of a modulation' do
      expect(bar_of_bass(length: 4) { key 'C major'; modulate to: 'G major' }).to all(eq(4))
    end

    it 'refuses a scale that is not a positive number' do
      expect { bar_of_bass(length: 0) { note 'A1', 16, [1] } }.to raise_error(ArgumentError, /length: must be/)
    end
  end
end
