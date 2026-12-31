module Archaeopteryx
  module Registrable

    def self.included(klass)

      klass.instance_variable_set(:@registry, {})

      klass.define_singleton_method :all do |&block|
        @registry.values
      end

      klass.define_singleton_method :[] do |key|
        klass.instance_variable_get(:@registry)[key]
      end

      klass.define_singleton_method :register do |*args, **options, &block|
        registry = klass.instance_variable_get(:@registry)
        next registry[args.first].redefine(*args, **options, &block) if registry.key?(args.first)

        registry[args.first] = new(*args, **options, &block)
        registry[args.first].load(&block)
      end

    end

    def redefine(*, **, &block)
      load(&block)
    end

    def load
      Archaeopteryx::Application.config.logger.warn("Default Registrable method called. #{self.class} does implement #load")
    end
  end
end
