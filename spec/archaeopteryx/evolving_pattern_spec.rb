require 'spec_helper'

RSpec.describe 'Evolving patterns' do
  let(:pattern) { [1, 0, 0, 1, 0, 0, 1, 0, 1, 0, 0, 1, 0, 0, 1, 0] }

  before { Archaeopteryx::Timeline.rewind }
  after { Archaeopteryx::Timeline.rewind }

  def clip_with(&definition)
    Archaeopteryx::Clip.new(:evolving).tap { |clip| clip.load(&definition) }
  end

  def patterns_over(bars, written = pattern, **options)
    clip = clip_with { note 'C4', 16, written, evolve: options }
    bars.map { |bar| clip.rythm_sequences_for(0, bar).first.probabilities }
  end

  def changed_steps(evolved) = evolved.zip(pattern).count { |now, before| now != before }

  it 'plays the pattern as written first, then varies it every few bars' do
    played = patterns_over(1..40, every: 4)

    expect(played.first(4)).to all(eq(pattern))
    expect(played.each_slice(4).map(&:uniq)).to all(have_attributes(size: 1))
    expect(played.uniq).to have_attributes(size: be > 4)
  end

  it 'builds each variation on the one before, changing at most two steps' do
    steps = patterns_over(1..200, every: 1).each_cons(2).map { |before, after| before.zip(after).count { |a, b| a != b } }

    expect(steps).to all(be <= 2)
  end

  it 'never changes the steps on the beat, silent or not' do
    on_the_beat = patterns_over(1..400, every: 1).map { |played| [0, 4, 8, 12].map { |step| played[step] } }

    expect(on_the_beat.uniq).to eq([[1, 0, 1, 0]])
  end

  it 'never drifts further from the written pattern than allowed' do
    expect(patterns_over(1..400, every: 1, drift: 0.25).map { |played| changed_steps(played) }.max).to be_between(3, 4)
  end

  it 'keeps about as many hits as written' do
    expect(patterns_over(1..400, every: 1).map { |played| played.count(&:positive?) }.minmax).to eq([5, 7])
  end

  it 'plays the same evolution again with the same seed, and another with another' do
    runs = [1, 1, 2].map { |seed| patterns_over(1..40, every: 2, seed:) }

    expect([runs[0] == runs[1], runs[0] == runs[2]]).to eq([true, false])
  end

  it 'evolves in lines written for each bar' do
    written = pattern
    clip = clip_with { each_bar { |_song| note 'C4', 16, written, evolve: { every: 1 } } }

    expect((1..20).map { |bar| clip.rythm_sequences_for(0, bar).first.probabilities }.uniq).to have_attributes(size: be > 5)
  end

  it 'keeps evolving when the song position goes back' do
    Archaeopteryx::Timeline.reach(16)
    first_pass = patterns_over(1..16, every: 1)
    Archaeopteryx::Timeline.reach(1)

    expect(patterns_over(1..16, every: 1)).not_to eq(first_pass)
  end

  it 'leaves the other probabilities of a pattern in place' do
    expect(patterns_over(1..100, [0.9, 0, 0.3, 0] * 4, every: 1).flatten.uniq).to contain_exactly(0.9, 0, 0.3)
  end

  it 'leaves a pattern it cannot vary alone' do
    expect([[0] * 16, [1], []].map { |written| patterns_over([1, 50], written, every: 1).uniq }).to eq([[[0] * 16], [[1]], [[]]])
  end

  it 'refuses settings it cannot use when the clip loads' do
    expect { patterns_over([1], every: 0) }.to raise_error(ArgumentError, /every: must be/)
    expect { patterns_over([1], drift: 2) }.to raise_error(ArgumentError, /drift: must be/)
    expect { patterns_over([1], evry: 2) }.to raise_error(ArgumentError, /evry/)
  end
end
