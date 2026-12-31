module Archaeopteryx
  class DurationCalculator
    STEPS_PER_BAR = 16
    TICKS_PER_STEP = 6

    # 960 ppqn is logic pro's default
    def initialize(bpm, ppqn = 96)
      self.bpm  = bpm
      self.ppqn = ppqn
      compute_ppqn_delta_time
    end

    # quarter note    = 24  (in logic pro)
    # eigthth note    = 480 ticks
    # seixteenth note = 240 ticks
    def timestamps_for(step, sixteenths = 1)
      on = (sixteenth * step).round
      [on, (on + sixteenth * sixteenths).round]
    end

    def sixteenth
      TICKS_PER_STEP * mpt
    end

    def tick
      mpt
    end

    private
    attr_accessor :bpm, :mpt, :ppqn

    def compute_ppqn_delta_time
      @mpt ||= (60_000_000_000 / bpm.to_f) / 24.to_f
    end

  end
end
