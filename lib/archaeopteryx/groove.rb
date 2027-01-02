require 'archaeopteryx/registrable'

module Archaeopteryx
  class Groove
    include Registrable

    Feel = Data.define(:swing, :velocity, :length, :pull)
    STRAIGHT = Feel.new(swing: 0, velocity: 1, length: nil, pull: 0)

    PHI = (1 + Math.sqrt(5)) / 2
    FULL_TURN = 2 * Math::PI
    HALF_HEIGHT = Math.sqrt(2) / 4
    JITTER_LEVELS = 2
    LAPS_IN_BARS = { swing: 13, velocity: 8, length: 5 }.freeze
    STARTING_ANGLES = { swing: 0.0, velocity: 2.1, length: 4.2 }.freeze

    class << self
      def register(name, **settings)
        return @registry[name].tap { |groove| groove.configure(**settings) } if @registry.key?(name)

        @registry[name] = new(name, **settings)
      end

      def point(angle)
        denominator = 1 + (Math.sin(angle)**2)
        [Math.cos(angle) / denominator, Math.sin(angle) * Math.cos(angle) / denominator]
      end

      def named(name)
        self[name] || raise(ArgumentError, "Groove #{name} not found.")
      end
    end

    attr_reader :name

    def initialize(name, **settings)
      @name = name
      configure(**settings)
    end

    def configure(swing: 0.08..0.30, velocity: 0.55..1.0, length: 0.2..0.85, laps: {}, phases: {},
                  swing_point: 0.0, bias: 0.35, spread: 0.5, jitter: 0.25, pull: 0.6, seed: nil)
      laps = per_walker(LAPS_IN_BARS, laps)
      phases = per_walker(STARTING_ANGLES, phases)
      @ranges = { swing:, velocity:, length: }
      @laps = laps
      @phases = phases
      @swing_point = swing_point
      @bias = bias
      @spread = spread
      @jitter = jitter
      @pull = pull
      @random = seed ? Random.new(seed) : Random.new
    end

    def at(bars_played)
      swing_x, swing_y = sample(:swing, bars_played)
      velocity_x, = sample(:velocity, bars_played)
      length_x, = sample(:length, bars_played)
      Feel.new(swing: within(:swing, swing_x), velocity: within(:velocity, velocity_x),
               length: within(:length, length_x), pull: (swing_y / HALF_HEIGHT).clamp(-1, 1) * @pull)
    end

    private

    def per_walker(defaults, given)
      unknown = given.keys - defaults.keys
      raise ArgumentError, "unknown groove walkers: #{unknown.join(', ')}" if unknown.any?

      defaults.merge(given)
    end

    def sample(walker, bars_played)
      angle = (FULL_TURN * bars_played / @laps[walker]) + @phases[walker] + (gaussian * @spread)
      with_jitter(*self.class.point(angle + (@bias * shortest_turn(@swing_point - angle))))
    end

    def with_jitter(x, y)
      JITTER_LEVELS.times do |level|
        jitter_x, jitter_y = self.class.point(@random.rand * FULL_TURN)
        scale = @jitter / (PHI**level)
        x += jitter_x * scale
        y += jitter_y * scale
      end
      [x, y]
    end

    def within(walker, x)
      range = @ranges[walker]
      range.begin + ((range.end - range.begin) * ((x + 1) / 2.0).clamp(0.0, 1.0))
    end

    def shortest_turn(angle)
      ((angle + Math::PI) % FULL_TURN) - Math::PI
    end

    def gaussian
      Math.sqrt(-2 * Math.log(1 - @random.rand)) * Math.cos(FULL_TURN * @random.rand)
    end
  end
end
