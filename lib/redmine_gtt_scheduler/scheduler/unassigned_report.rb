module RedmineGttScheduler
  module Scheduler
    # Explains why issues came back unassigned.
    #
    # VROOM does not say why: an unassigned entry carries only id, type and the
    # echoed description/location. So the reasons here are derived locally by
    # re-examining the same problem the run was solved from, and the UI labels
    # them as such rather than pretending the solver reported them.
    class UnassignedReport
      MISSING_SKILLS = :missing_skills
      OVER_CAPACITY = :over_capacity
      OUTSIDE_WORKING_HOURS = :outside_working_hours
      LONGER_THAN_SHIFT = :service_longer_than_shift
      WINDOW_TOO_SHORT = :window_too_short
      NO_ROOM = :no_room_in_plan
      UNKNOWN = :unknown

      def self.call(run)
        new(run).call
      end

      def initialize(run)
        @run = run
      end

      # => { issue_id => reason symbol }
      def call
        ids = @run.unassigned_issue_ids
        return {} if ids.empty?

        problem = ProblemBuilder.new(@run).build
        # Shipment stops are diagnosable like jobs: they carry their own
        # window and service, plus the pair's skills and amount.
        stops = problem.jobs.index_by(&:id)
        problem.shipments.each do |shipment|
          stops[shipment.pickup.id] = shipment.pickup
          stops[shipment.delivery.id] = shipment.delivery
        end
        ids.each_with_object({}) do |id, out|
          out[id] = reason_for(stops[id], problem.vehicles)
        end
      end

      private

      def reason_for(job, vehicles)
        return UNKNOWN if job.nil? || vehicles.empty?

        # Hard constraints first, and each later analysis only looks at
        # the vehicles that survive the earlier ones: "outside working
        # hours" would be misleading if the overlapping shift belongs to
        # a resource that could never take the job anyway.
        capable = capable_vehicles(job, vehicles)
        return MISSING_SKILLS if capable.empty?

        capable = fitting_vehicles(job, capable)
        return OVER_CAPACITY if capable.empty?

        open_at, close_at = job.time_window
        return UNKNOWN if open_at.nil? || close_at.nil?

        windows = capable.map(&:time_window).compact
        overlapping = windows.select { |from, to| from < close_at && to > open_at }
        return OUTSIDE_WORKING_HOURS if overlapping.empty?

        longest = overlapping.map { |from, to| to - from }.max
        return LONGER_THAN_SHIFT if job.service.to_i > longest

        # The work has to fit into the part of a shift that lies inside the
        # issue's own window.
        usable = overlapping.map { |from, to| [to, close_at].min - [from, open_at].max }.max
        return WINDOW_TOO_SHORT if job.service.to_i > usable

        NO_ROOM
      end

      def capable_vehicles(job, vehicles)
        required = Array(job.skills)
        return vehicles if required.empty?

        vehicles.select { |vehicle| (required - Array(vehicle.skills)).empty? }
      end

      def fitting_vehicles(job, vehicles)
        load = job.delivery&.first.to_i
        return vehicles unless load.positive?

        vehicles.select { |vehicle| vehicle.capacity.nil? || vehicle.capacity.first.to_i >= load }
      end
    end
  end
end
