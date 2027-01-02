require 'archaeopteryx/duration_calculator'

module Archaeopteryx
  class Live
    attr_reader :instruments

    def generate_beats(bar: 0)
      Instrument.all.flat_map do |instrument|
        silent_on_failure(instrument, bar) { instrument.generate_bar(bar) }
      end
    end

    private

    def silent_on_failure(player, bar)
      yield
    rescue StandardError => e
      Application.config.logger.error "#{player.name} is silent in bar #{bar}: #{e.class}: #{e.message}"
      []
    end
  end
end
