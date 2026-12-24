require 'json'
require 'net/http'
require 'openssl'
require 'uri'

module RedmineGttScheduler
  module Scheduler
    # Talks to a vroom-express instance over HTTP JSON.
    # https://github.com/VROOM-Project/vroom-express
    class VroomExpressAdapter < Adapter
      def initialize(url: nil, transport: nil)
        @url = url || RedmineGttScheduler.vroom_url
        @transport = transport
      end

      def solve(problem)
        request = build_request(problem)
        response = parse_response(post(request))
        if response['code'] != 0
          raise vroom_error(response)
        end

        validate_routes(problem, response)
        build_solution(problem, request, response)
      end

      def build_request(problem)
        request = {
          'jobs' => problem.jobs.map do |job|
            {
              'id' => job.id,
              'location' => job.location,
              'service' => job.service,
              'time_windows' => [start_window(job.time_window, job.service)],
              'priority' => job.priority
            }.tap do |j|
              j['skills'] = job.skills if job.skills.present?
              j['delivery'] = job.delivery if job.delivery.present?
            end
          end,
          'vehicles' => problem.vehicles.map do |vehicle|
            {
              'id' => vehicle.id,
              'start' => vehicle.start,
              'end' => vehicle.end,
              'time_window' => vehicle.time_window
            }.tap do |v|
              v['skills'] = vehicle.skills if vehicle.skills.present?
              v['capacity'] = vehicle.capacity if vehicle.capacity.present?
              if vehicle.breaks.present?
                v['breaks'] = vehicle.breaks.map do |brk|
                  {'id' => brk[:id],
                   'time_windows' => [start_window(brk[:time_window], brk[:service])],
                   'service' => brk[:service]}
                end
              end
            end
          end
        }
        if problem.shipments.any?
          request['shipments'] = problem.shipments.map do |shipment|
            {
              'pickup' => shipment_stop(shipment.pickup),
              'delivery' => shipment_stop(shipment.delivery),
              'priority' => shipment.priority
            }.tap do |s|
              s['amount'] = shipment.amount if shipment.amount.present?
              s['skills'] = shipment.skills if shipment.skills.present?
            end
          end
        end
        # `g` asks VROOM for the road geometry of each route. It costs response
        # size and a little solver time, hence the setting.
        request['options'] = {'g' => true} if RedmineGttScheduler.request_geometry?
        request
      end

      # Response step types that are stops at an issue. Everything else
      # (start, end, break) is not an assignment.
      STOP_KINDS = {'job' => nil, 'pickup' => 'pickup', 'delivery' => 'delivery'}.freeze

      private

      def shipment_stop(stop)
        {
          'id' => stop.id,
          'location' => stop.location,
          'service' => stop.service,
          'time_windows' => [start_window(stop.time_window, stop.service)]
        }
      end

      # A Problem window is the time in which the work has to be done; for
      # VROOM it is the time in which it may start, so the duration comes off
      # the end. Work can be slightly longer than its window, because times are
      # rounded to the step of the time fields; it may then only start right at
      # the opening.
      def start_window(window, duration)
        open_at, close_at = window
        [open_at, [close_at - duration.to_i, open_at].max]
      end

      def post(request)
        return @transport.call(request.to_json) if @transport

        uri = URI.parse(@url)
        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl = uri.scheme == 'https'
        http.open_timeout = 10
        http.read_timeout = RedmineGttScheduler.solver_timeout
        response = http.post(uri.path.presence || '/', request.to_json,
                             'Content-Type' => 'application/json')
        @http_status = response.code
        response.body
      rescue SystemCallError, SocketError, IOError, Timeout::Error,
             OpenSSL::SSL::SSLError, Net::ProtocolError, Net::HTTPBadResponse => e
        raise SolverError, "solver unreachable at #{@url}: #{e.message}"
      end

      # Every VROOM answer, errors included, is an object with an integer code.
      # Anything else comes from a proxy or another service and must not pass
      # for a plan without routes.
      def parse_response(body)
        response = JSON.parse(body.to_s)
        return response if response.is_a?(Hash) && response['code'].is_a?(Integer)

        raise unexpected_response
      rescue JSON::ParserError
        raise unexpected_response
      end

      # VROOM names the coordinates it could not route, and everyone who may
      # see the run reads the message, so its text goes to the log only.
      def vroom_error(response)
        Rails.logger.error("[Scheduler] VROOM error #{response['code']}: #{response['error']}")
        SolverError.new("VROOM error #{response['code']}, see the Redmine log for details")
      end

      def unexpected_response
        status = " (HTTP #{@http_status})" if @http_status
        SolverError.new("the answer is not a VROOM response#{status}, check the solver URL")
      end

      # The stops are written to issues later, so only accept what was asked for.
      def validate_routes(problem, response)
        routes = response.fetch('routes', [])
        unless routes.is_a?(Array) && routes.all? { |route| valid_route?(route) }
          raise SolverError, 'the solver returned malformed routes'
        end

        unassigned = response.fetch('unassigned', [])
        unless unassigned.is_a?(Array) && unassigned.all?(Hash)
          raise SolverError, 'the solver returned a malformed list of unassigned issues'
        end

        stops = problem.jobs + problem.shipments.flat_map { |s| [s.pickup, s.delivery] }
        returned = routes.flat_map { |route| route.fetch('steps', []) }
                         .select { |step| STOP_KINDS.key?(step['type']) }
        unknown = ((returned + unassigned).map { |entry| entry['id'] } - stops.map(&:id)) +
                  (routes.map { |route| route['vehicle'] } - problem.vehicles.map(&:id))
        return if unknown.empty?

        raise SolverError, "the solver returned unknown ids: #{unknown.uniq.first(10).join(', ')}"
      end

      def valid_route?(route)
        return false unless route.is_a?(Hash)

        steps = route.fetch('steps', [])
        steps.is_a?(Array) && steps.all? { |step| valid_step?(step) }
      end

      # A stop without times would otherwise be planned for 1970.
      def valid_step?(step)
        return false unless step.is_a?(Hash)

        !STOP_KINDS.key?(step['type']) || (step['arrival'].is_a?(Integer) && step['service'].is_a?(Integer))
      end

      # Only routes that actually carry geometry; absent when `g` was not asked
      # for, which the map handles by falling back to straight legs.
      def geometries_of(response)
        response.fetch('routes', []).each_with_object({}) do |route, out|
          geometry = route['geometry']
          out[route['vehicle']] = geometry if geometry.present?
        end
      end

      def build_solution(problem, request, response)
        assignments = []
        response.fetch('routes', []).each do |route|
          sequence = 0
          previous_duration = 0
          route.fetch('steps', []).each do |step|
            travel = step['duration'].to_i - previous_duration
            previous_duration = step['duration'].to_i
            next unless STOP_KINDS.key?(step['type'])

            sequence += 1
            service_start = step['arrival'].to_i + step['waiting_time'].to_i
            assignments << Solution::Assignment.new(
              issue_id: step['id'],
              # Multi-day problems use synthetic vehicle ids (one vehicle
              # per resource per day); the problem maps them back.
              resource_id: problem.resource_id_for(route['vehicle']),
              sequence: sequence,
              starts_at: Time.at(service_start).utc,
              ends_at: Time.at(service_start + step['service'].to_i).utc,
              travel_seconds: travel,
              kind: STOP_KINDS[step['type']]
            )
          end
        end

        Solution.new(
          assignments: assignments,
          unassigned_ids: response.fetch('unassigned', []).map { |u| u['id'] },
          request: request,
          raw: response,
          route_geometries: geometries_of(response)
        )
      end
    end

    # Registered at load time, like Redmine's own field formats, so the
    # default backend exists as soon as the class does.
    Scheduler.register_adapter(Scheduler::DEFAULT_ADAPTER_NAME, Scheduler::VroomExpressAdapter)
  end
end
