require 'spec_helper'

RSpec.describe Archaeopteryx::Groove do
  let(:sixteenth) { 60_000_000_000 / Archaeopteryx::Application.config.bpm / 4.0 }
  let(:still) { { spread: 0, bias: 0, jitter: 0, pull: 0, swing: 0..0, velocity: 1..1, length: 1..1 } }

  before { Archaeopteryx::Timeline.rewind }

  after do
    Archaeopteryx::Timeline.rewind
    described_class.instance_variable_get(:@registry).delete(:hat)
  end

  def groove(**settings) = described_class.register(:hat, **settings)

  def notes_of(bar: 1, **options)
    clip = Archaeopteryx::Clip.new(:grooving).tap { |new_clip| new_clip.load { note 'C4', 16, [1] * 16, groove: :hat, **options } }
    track = Archaeopteryx::Track.new(0)
    track.play(bar, clip, false)
    track.generate(bar)
  end

  def offsets(notes) = notes.each_with_index.map { |note, step| ((note.on_timestamp / sixteenth) - step).round(3) }
  def lengths(notes) = notes.map { |note| (note.duration / sixteenth).round(3) }

  describe 'the curve' do
    it 'crosses itself in the middle and reaches its tips at 1 and -1' do
      tips = [0, Math::PI, Math::PI / 2].map { |angle| described_class.point(angle).map { |axis| axis.round(6) } }

      expect(tips).to eq([[1, 0], [-1, 0], [0, 0]])
    end
  end

  it 'swings only the off steps, within its range' do
    groove(**still, swing: 0.1..0.3)
    off_beats, on_beats = offsets(notes_of).each_with_index.partition { |_offset, step| step.odd? }

    expect(off_beats.map(&:first)).to all(be_between(0.1, 0.3))
    expect(on_beats.map(&:first)).to all(eq(0))
  end

  it 'walks velocity and length along their own curves' do
    groove(**still, velocity: 0.5..1.0, length: 0.2..0.8, laps: { velocity: 1, length: 2 })
    notes = notes_of(velocity: [100])

    expect(notes.map(&:velocity)).to all(be_between(50, 100))
    expect(lengths(notes)).to all(be_between(0.2, 0.8))
    expect(notes.map(&:velocity).minmax).to match([be_within(3).of(50), be_within(3).of(100)])
    expect(lengths(notes).uniq).to have_attributes(size: be > 8)
  end

  it 'leans toward its swing point' do
    groove(**still, velocity: 0.5..1.0, bias: 1, swing_point: Math::PI)

    expect(notes_of(velocity: [100]).map(&:velocity)).to all(eq(50))
  end

  it 'jitters around the curve when asked to' do
    groove(**still, velocity: 0.5..1.0, bias: 1, swing_point: Math::PI, jitter: 0.5, seed: 1)

    expect(notes_of(velocity: [100]).map(&:velocity).uniq).to have_attributes(size: be > 3)
  end

  it 'pushes and drags hits by up to its pull in clock ticks, never before the bar' do
    groove(**still, pull: 0.6, laps: { swing: 1 })
    moved = offsets(notes_of)

    expect(moved).to all(be_between(-0.1, 0.1)).and(include(be_negative, be_positive))
    expect(moved.first).to be >= 0
  end

  it 'keeps a length or gate written on the note' do
    groove(**still, length: 0.2..0.3)

    expect(lengths(notes_of(length: 0.5))).to all(eq(0.5))
  end

  it 'repeats itself with the same seed' do
    expect(Array.new(2) { groove(seed: 4).then { offsets(notes_of) } }.uniq).to have_attributes(size: 1)
  end

  it 'walks on when the song position goes back, instead of replaying the same bars' do
    groove(**still, velocity: 0.1..1.0)
    Archaeopteryx::Timeline.reach(4)
    before_the_jump = notes_of(bar: 1).map(&:velocity)
    Archaeopteryx::Timeline.reach(1)

    expect(notes_of(bar: 1).map(&:velocity)).not_to eq(before_the_jump)
    expect(Archaeopteryx::Timeline.running_bar(1)).to eq(5)
  end

  it 'can be tuned again under the same name' do
    groove(**still, velocity: 0.5..0.5)
    groove(**still, velocity: 0.2..0.2)

    expect(notes_of(velocity: [100]).map(&:velocity)).to all(eq(20))
  end

  it 'refuses a setting it does not know' do
    expect { groove(swang: 1) }.to raise_error(ArgumentError, /swang/)
    expect { groove(laps: { swang: 1 }) }.to raise_error(ArgumentError, /swang/)
  end

  it 'names a groove that does not exist' do
    expect { notes_of }.to raise_error(ArgumentError, 'Groove hat not found.')
  end
end
