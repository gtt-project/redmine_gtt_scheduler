require File.expand_path('../test_helper', __dir__)

# What is sent to the solver, and what is accepted back.
class SolverExchangeTest < ActiveSupport::TestCase
  include SchedulerTestHelper

  fixtures :projects, :users, :email_addresses, :trackers, :projects_trackers,
           :issue_statuses, :issues, :enumerations, :enabled_modules,
           :members, :member_roles, :roles

  Builder = RedmineGttScheduler::Scheduler::ProblemBuilder
  Adapter = RedmineGttScheduler::Scheduler::VroomExpressAdapter
  SolverError = RedmineGttScheduler::Scheduler::Adapter::SolverError
  EMPTY = {'code' => 0, 'routes' => [], 'unassigned' => []}.freeze

  def setup
    @project = Project.find(1)
    @user = User.find(2)
    @day = Date.new(2026, 8, 3)
    enable_scheduler(@project)
    Issue.where(project_id: @project.id).update_all(geom: nil, start_date: nil, due_date: nil)
    @issue = Issue.find(1)
    @point = RGeo::Geographic.spherical_factory(srid: 4326).point(139.7, 35.68).to_s
    @issue.update_columns(geom: @point, estimated_hours: 1.0)
    @resource = build_resource(@project)
  end

  # VROOM reads a time window as the slots in which service may start.
  test 'work is planned to end within the time window of the issue' do
    @issue.reload.update!(start_date: @day, due_date: @day, start_time: '09:00', due_time: '12:00')

    assert_equal [[at(9), at(11)]], request['jobs'].first['time_windows']
  end

  # Rounding both ends to the 15 minute step can shorten a window that much.
  test 'a window shortened by rounding leaves its start as the only slot' do
    @issue.reload.update!(start_date: @day, due_date: @day, start_time: '09:00', due_time: '09:45')

    assert_equal [[at(9), at(9)]], request['jobs'].first['time_windows']
  end

  test 'work that is longer than its window is excluded with a reason' do
    @issue.reload.update!(start_date: @day, due_date: @day, start_time: '09:00', due_time: '09:30')

    assert_empty problem.jobs
    assert_equal 'longer_than_window', problem.excluded[@issue.id]
  end

  test 'a break is planned to end within its window' do
    @resource.update!(break_starts: '12:00', break_ends: '13:00', break_minutes: 45)

    assert_equal [[at(12), at(12, 15)]], request['vehicles'].first['breaks'].first['time_windows']
  end

  test 'a break longer than its window is rejected' do
    @resource.assign_attributes(break_starts: '12:00', break_ends: '12:30', break_minutes: 45)

    assert_not @resource.valid?
    assert @resource.errors[:break_minutes].any?
  end

  test 'shipment stops end within their windows too' do
    delivery = Issue.find(2)
    delivery.update_columns(geom: @point, estimated_hours: 2.0)
    with_shipments do
      IssueRelation.create!(issue_from: @issue, issue_to: delivery, relation_type: 'blocks')
      shipment = request['shipments'].first
      day_end = at(0) + 1.day.to_i

      assert_equal [[at(0), day_end - 3600]], shipment['pickup']['time_windows']
      assert_equal [[at(0), day_end - 7200]], shipment['delivery']['time_windows']
    end
  end

  # New York moves its clocks at 02:00 on this day.
  test 'working hours and breaks are wall-clock times on the day of a clock change' do
    zone = 'Eastern Time (US & Canada)'
    Setting.plugin_redmine_issue_datetime =
      Setting.plugin_redmine_issue_datetime.merge('reference_zone' => zone)
    @resource.update!(break_starts: '12:00', break_ends: '13:00', break_minutes: 60)
    @day = Date.new(2026, 3, 8)
    vehicle = problem.vehicles.first

    times = (vehicle.time_window + vehicle.breaks.first[:time_window]).map do |epoch|
      Time.at(epoch).in_time_zone(zone).strftime('%H:%M')
    end
    assert_equal %w[08:00 17:00 12:00 13:00], times
  end

  # Core owns the dates of such an issue, so planned dates would be replaced
  # at the next change of a subtask.
  test 'an issue whose dates come from its subtasks is excluded with a reason' do
    Issue.generate!(project: @project, tracker: @issue.tracker, parent_issue_id: @issue.id)

    with_settings parent_issue_dates: 'derived' do
      assert_equal 'dates_from_subtasks', problem.excluded[@issue.id]
    end
    with_settings parent_issue_dates: 'independent' do
      assert_equal [@issue.id], problem.jobs.map(&:id)
    end
  end

  test 'coordinates outside the valid range are rejected' do
    {start_lng: 181, start_lat: -91, end_lng: -180.5, end_lat: 90.5}.each do |attribute, value|
      resource = SchedulerResource.find(@resource.id)
      resource.assign_attributes(attribute => value)

      assert_not resource.valid?, "#{attribute}=#{value}"
      I18n.with_locale(:ja) do
        assert_not_includes resource.tap(&:valid?).errors.full_messages.to_sentence, 'must be'
      end
    end
  end

  # An error page or another service answering is not an empty plan.
  test 'a response that is not a VROOM solution is an error' do
    ['{}', '[]', '"ok"', '{"error":"nope"}', '{"code":0,"routes":"none"}',
     '{"code":0,"routes":[1]}', '{"code":0,"unassigned":null}',
     %({"code":0,"routes":[{"vehicle":#{@resource.id},"steps":[{"type":"job","id":1}]}]}),
     '<html></html>'].each do |body|
      assert_raises(SolverError, body) { solve(body) }
    end
  end

  test 'a response naming an issue or vehicle that was not sent is an error' do
    stop = {'type' => 'job', 'id' => 2, 'arrival' => at(9), 'service' => 60, 'duration' => 0}
    foreign_issue = EMPTY.merge('routes' => [{'vehicle' => @resource.id, 'steps' => [stop]}])
    foreign_vehicle = EMPTY.merge('routes' => [{'vehicle' => 999, 'steps' => [stop.merge('id' => 1)]}])

    foreign_unassigned = EMPTY.merge('unassigned' => [{'id' => 2, 'type' => 'job'}])

    [foreign_issue, foreign_vehicle, foreign_unassigned].each do |response|
      assert_raises(SolverError) { solve(response.to_json) }
    end
  end

  test 'connection problems are reported as an unreachable solver' do
    [EOFError.new, OpenSSL::SSL::SSLError.new('bad'), Net::WriteTimeout.new,
     Net::HTTPBadResponse.new, Errno::ECONNREFUSED.new].each do |error|
      Net::HTTP.any_instance.stubs(:post).raises(error)
      raised = assert_raises(SolverError, error.class.name) do
        Adapter.new(url: 'http://solver.test').solve(problem)
      end
      assert_includes raised.message, 'unreachable'
    end
  end

  private

  def problem
    Builder.new(build_run(@project, @user, @day)).build
  end

  def request
    Adapter.new(transport: ->(_) { EMPTY.to_json }).build_request(problem)
  end

  def solve(body)
    Adapter.new(transport: ->(_) { body }).solve(problem)
  end

  def at(hour, minute = 0)
    Time.utc(@day.year, @day.month, @day.day, hour, minute).to_i
  end

  def with_shipments
    previous = Setting.plugin_redmine_gtt_scheduler
    Setting.plugin_redmine_gtt_scheduler = previous.merge('shipment_relation_type' => 'blocks')
    yield
  ensure
    Setting.plugin_redmine_gtt_scheduler = previous
  end
end
