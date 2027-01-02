module Archaeopteryx
  class Humanization
    NANOSECONDS_PER_MILLISECOND = 1_000_000

    def initialize(velocity: 0, timing: 0, seed: nil)
      @velocity = velocity
      @timing = timing * NANOSECONDS_PER_MILLISECOND
      @random = seed ? Random.new(seed) : Random.new
    end

    def apply(notes)
      notes.each { |note| note.nudge(velocity: jitter(@velocity), nanoseconds: jitter(@timing).round) }
    end

    private

    def jitter(range)
      range.zero? ? 0 : @random.rand(-range..range)
    end
  end
end
