require 'spec_helper'

RSpec.describe Archaeopteryx::Song do
  let(:registries) { [Archaeopteryx::Clip, Archaeopteryx::Instrument, Archaeopteryx::Automation] }

  before do
    described_class.arrange do
      section :intro, 24
      section :drop, 8
      section :outro
    end
    Archaeopteryx::Clip.register(:sectioned) { note 'C4', 16, [1], velocity: [100] }
  end

  after do
    registries.each { |type| type.instance_variable_get(:@registry).delete(:sectioned) }
    described_class.forget
  end

  def instrument(&definition)
    Archaeopteryx::Instrument.register(:sectioned, 0, &definition)
    Archaeopteryx::Instrument[:sectioned]
  end

  def bars_played(player, bars) = bars.select { |bar| player.generate_bar(bar).any? }
  def velocities(player, bars) = bars.map { |bar| player.generate_bar(bar).first.velocity }

  describe '.arrange' do
    it 'places each section after the one before, the last one without an end' do
      expect(%i[intro drop outro].map { |name| described_class.bars_of(name) }).to eq([1..24, 25..32, 33..])
    end

    it 'refuses a section after one without an end, a repeated name and a bad length' do
      expect { described_class.arrange { section(:a) && section(:b, 4) } }.to raise_error(ArgumentError, /a has no end/)
      expect { described_class.arrange { 2.times { section :a, 4 } } }.to raise_error(ArgumentError, /already has a section a/)
      expect { described_class.arrange { section :a, 0 } }.to raise_error(ArgumentError, /whole number of bars/)
    end

    it 'names the sections it knows when asked for another' do
      expect { described_class.bars_of(:bridge) }.to raise_error(ArgumentError, ':bridge is not a section (intro, drop, outro)')
    end
  end

  describe 'playing an instrument in a section' do
    it 'plays every bar of the section' do
      expect(bars_played(instrument { play :drop, :sectioned }, 20..40)).to eq((25..32).to_a)
    end

    it 'plays some bars of the section, counted from its start' do
      player = instrument do
        play :intro, :sectioned, bars: 13..16
        play :drop, :sectioned, bars: 7..
      end

      expect(bars_played(player, 1..40)).to eq([13, 14, 15, 16, 31, 32])
    end

    it 'plays on for as long as the last section lasts' do
      expect(bars_played(instrument { play :outro, :sectioned }, [32, 33, 5000])).to eq([33, 5000])
    end

    it 'lets a clip written for one bar win over one without an end' do
      Archaeopteryx::Clip.register(:fill) { note 'D4', 16, [1] }
      player = instrument do
        play 40, :fill
        play :outro, :sectioned
      end

      expect([39, 40].map { |bar| player.generate_bar(bar).first.pitch }).to eq([60, 62])
    end

    it 'moves with the sections when the arrangement is saved again' do
      player = instrument { play :drop, :sectioned }
      described_class.arrange do
        section :intro, 4
        section :drop, 2
      end

      expect(bars_played(player, 1..40)).to eq([5, 6])
    end

    it 'keeps the previous arrangement when an instrument needs a section the new one lacks' do
      player = instrument { play :drop, :sectioned }

      expect { described_class.arrange { section :intro, 4 } }.to raise_error(ArgumentError, /:drop is not a section/)
      expect([described_class.bars_of(:drop), bars_played(player, 20..40)]).to eq([25..32, (25..32).to_a])
    end

    it 'refuses bars outside the section' do
      expect { instrument { play :drop, :sectioned, bars: 5..9 } }.to raise_error(ArgumentError, /drop lasts 8 bars/)
    end
  end

  describe 'fades' do
    it 'rises from the fade floor to full velocity' do
      player = instrument { play :intro, :sectioned, fade_in: 3 }

      expect(velocities(player, 1..5)).to eq([70, 80, 90, 100, 100])
    end

    it 'falls to the fade floor on the last bar' do
      player = instrument { play :intro, :sectioned, fade_out: 2, fade_floor: 0.5 }

      expect(velocities(player, 21..24)).to eq([100, 100, 75, 50])
    end

    it 'rises into a section without an end' do
      expect(velocities(instrument { play :outro, :sectioned, fade_in: 2 }, [33, 34, 35, 900])).to eq([70, 85, 100, 100])
    end

    it 'cannot fade out of a section without an end' do
      expect { instrument { play :outro, :sectioned, fade_out: 2 } }.to raise_error(ArgumentError, /no end to fade out/)
    end
  end

  describe 'each_bar in a clip' do
    def clip_with(&definition)
      Archaeopteryx::Clip.new(:arranged).tap { |clip| clip.load(&definition) }
    end

    it 'tells the clip where it is in the song' do
      seen = []
      clip = clip_with { each_bar { |song| seen << [song.section, song.bar, song.in?(:drop), song.last_bar?] } }
      [1, 24, 25].each { |bar| clip.rythm_sequences_for(0, bar) }

      expect(seen).to eq([[:intro, 1, false, false], [:intro, 24, false, true], [:drop, 1, true, false]])
    end

    it 'measures progress through the section' do
      seen = []
      clip = clip_with { each_bar { |song| seen << song.progress } }
      [25, 32, 33].each { |bar| clip.rythm_sequences_for(0, bar) }

      expect(seen).to eq([0.0, 1.0, 0.0])
    end

    it 'adds lines in the key of the clip, next to those on every bar' do
      clip = clip_with do
        key 'A minor'
        note 1, 16, [1]
        each_bar { |song| note 5, 16, [1] if song.in?(:drop) }
      end

      expect([1, 25].map { |bar| clip.rythm_sequences_for(0, bar).map(&:pitches) }).to eq([[%w[A4]], [%w[A4], %w[E5]]])
    end

    it 'works without an arrangement' do
      described_class.forget
      seen = []
      clip_with { each_bar { |song| seen << [song.section, song.bar] } }.rythm_sequences_for(0, 7)

      expect(seen).to eq([[:song, 7]])
    end

    it 'says when the arrangement is over' do
      described_class.arrange { section :intro, 4 }
      seen = []
      clip_with { each_bar { |song| seen << [song.section, song.bar] } }.rythm_sequences_for(0, 6)

      expect(seen).to eq([[:finished, 2]])
    end
  end

  describe 'automation in a section' do
    it 'moves over the section, or some of its bars, and follows it when it moves' do
      Archaeopteryx::Automation.register(:sectioned) do
        lane :verb, cc: 22, channel: 2
        move :verb, :drop, 118
        move :verb, :intro, 60 => 127, bars: 23..24
      end
      moving = -> { (1..40).select { |bar| Archaeopteryx::Automation[:sectioned].generate_bar(bar).any? } }
      before = moving.call
      described_class.arrange { section(:intro, 24) && section(:drop, 2) }

      expect([before, moving.call]).to eq([(23..32).to_a, (23..26).to_a])
    end
  end
end
