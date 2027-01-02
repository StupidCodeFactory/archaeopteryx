module Archaeopteryx
  class Mutator
    BEATS_PER_BAR = 4
    MOVES = %i[move_hit add_hit drop_hit].freeze
    HIT_COUNT_TOLERANCE = 0.25
    SEED_STRIDE = 1_000_003

    class << self
      def lineages
        @lineages ||= {}
      end
    end

    def initialize(pattern, steps_per_bar, every: 4, drift: 0.25, seed: 1)
      raise ArgumentError, "every: must be a whole number of bars, got #{every.inspect}" unless every.is_a?(Integer) && every.positive?
      raise ArgumentError, "drift: must be from 0 to 1, got #{drift.inspect}" unless drift.is_a?(Numeric) && (0..1).cover?(drift)

      @pattern = pattern.dup.freeze
      @free_steps = pattern.each_index.reject { |step| on_the_beat?(step, steps_per_bar) }
      @every = every
      @most_changes = (drift * pattern.size).floor
      @seed = seed
      @lineage = self.class.lineages[[@pattern, steps_per_bar, drift, seed]] ||= [@pattern]
    end

    def pattern_at(bar)
      generation = (bar - 1) / @every
      @lineage << survivor(@lineage.last, @lineage.size) while @lineage.size <= generation
      @lineage[generation]
    end

    private

    def on_the_beat?(step, steps_per_bar)
      (step % Rational(steps_per_bar, BEATS_PER_BAR)).zero?
    end

    def survivor(current, generation)
      random = Random.new((@seed * SEED_STRIDE) + generation)
      variation = send(MOVES.sample(random:), current, random)
      works?(variation) ? variation : current
    end

    def works?(variation)
      variation.zip(@pattern).count { |now, written| now != written } <= @most_changes &&
        (hits(variation) - hits(@pattern)).abs <= [hits(@pattern) * HIT_COUNT_TOLERANCE, 1].max
    end

    def hits(pattern)
      pattern.count(&:positive?)
    end

    def move_hit(current, random)
      from = playing(current).sample(random:)
      to = [from - 1, from + 1].intersection(silent(current)).sample(random:) if from
      to ? with(current, from => 0, to => current[from]) : current
    end

    def add_hit(current, random)
      step = silent(current).sample(random:)
      likelihood = @pattern.select(&:positive?).sample(random:)
      step && likelihood ? with(current, step => likelihood) : current
    end

    def drop_hit(current, random)
      step = playing(current).sample(random:)
      step ? with(current, step => 0) : current
    end

    def playing(current)
      @free_steps.select { |step| current[step].positive? }
    end

    def silent(current)
      @free_steps.reject { |step| current[step].positive? }
    end

    def with(current, changes)
      current.each_with_index.map { |value, step| changes.fetch(step, value) }
    end
  end
end
