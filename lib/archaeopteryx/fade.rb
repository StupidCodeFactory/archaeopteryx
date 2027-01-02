module Archaeopteryx
  class Fade
    def initialize(bars, fade_in: 0, fade_out: 0, floor: 0.7)
      raise ArgumentError, 'there is no end to fade out before' if fade_out.positive? && bars.end.nil?
      raise ArgumentError, "fade_floor: must be from 0 to 1, got #{floor.inspect}" unless (0..1).cover?(floor)

      @first_bar = bars.begin
      @last_bar = bars.end && bars.max
      @fade_in = fade_in
      @fade_out = fade_out
      @floor = floor
    end

    def at(bar)
      [risen(bar - @first_bar, @fade_in), @fade_out.zero? ? 1 : risen(@last_bar - bar, @fade_out)].min
    end

    private

    def risen(bars_from_edge, length)
      return 1 if bars_from_edge >= length

      @floor + ((1 - @floor) * bars_from_edge / length.to_f)
    end
  end
end
