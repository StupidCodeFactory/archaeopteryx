require 'archaeopteryx/ramp'

module Archaeopteryx
  class Sweep
    def initialize(number, from:, to:, bars: 1, curve: 1, channel: nil)
      ControlChange.validate!(number, channel)
      @number = number
      @ramp = Ramp.new(from, to, bars:, curve:)
      @bars = bars
      @channel = channel
    end

    def at_bar(bar_offset, _song_bar)
      ControlLane.new(@number, @ramp.points(bar_offset % @bars), channel: @channel)
    end
  end
end
