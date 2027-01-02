require 'archaeopteryx/duration_calculator'

module Archaeopteryx
  class Live
    attr_reader :instruments

    def generate_beats(bar: 0)
      Timeline.reach(bar)
      automated = events_of(Automation.all, bar)
      without_lanes_of(automated, events_of(Instrument.all, bar)) + automated
    end

    private

    def events_of(players, bar)
      players.flat_map { |player| silent_on_failure(player, bar) { player.generate_bar(bar) } }
    end

    def without_lanes_of(automated, events)
      moving_lanes = automated.map(&:lane).uniq
      events.reject { |event| event.is_a?(ControlChange) && moving_lanes.include?(event.lane) }
    end

    def silent_on_failure(player, bar)
      yield
    rescue StandardError => e
      Application.config.logger.error "#{player.name} is silent in bar #{bar}: #{e.class}: #{e.message}"
      []
    end
  end
end
