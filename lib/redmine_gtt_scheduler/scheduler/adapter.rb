module RedmineGttScheduler
  module Scheduler
    # Base class for solver backends.
    class Adapter
      # The message is shown to everyone who may see the run, also to users who
      # may not see all of its issues. Keep issue data and coordinates out.
      class SolverError < StandardError; end

      # Takes a Scheduler::Problem, returns a Scheduler::Solution.
      def solve(problem)
        raise NotImplementedError
      end
    end
  end
end
