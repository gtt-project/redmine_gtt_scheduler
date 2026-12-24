require File.expand_path('../test_helper', __dir__)

# What happens when a run, or the data it was solved from, changes underneath.
class RunLifecycleTest < ActiveSupport::TestCase
  include SchedulerTestHelper

  fixtures :projects, :users, :email_addresses, :trackers, :projects_trackers,
           :issue_statuses, :issues, :journals, :journal_details, :enumerations,
           :enabled_modules, :members, :member_roles, :roles, :watchers

  Applier = RedmineGttScheduler::Scheduler::SolutionApplier
  Solver = RedmineGttScheduler::Scheduler::Solver
  Adapter = RedmineGttScheduler::Scheduler::VroomExpressAdapter

  def setup
    @project = Project.find(1)
    @user = User.find(2)
    @day = Date.new(2026, 8, 3)
    enable_scheduler(@project)
    Issue.where(project_id: @project.id).update_all(geom: nil, start_date: nil, due_date: nil)
    @issue = Issue.find(1)
    point = RGeo::Geographic.spherical_factory(srid: 4326).point(139.7, 35.68)
    @issue.update_columns(geom: point.to_s)
    @resource = build_resource(@project, user: User.find(3))
    @run = build_run(@project, @user, @day)
  end

  test 'a run is only solved once' do
    [SchedulerRun::APPLIED, SchedulerRun::PROPOSED, SchedulerRun::DISCARDED].each do |status|
      @run.update!(status: status)
      adapter = mock
      adapter.expects(:solve).never

      Solver.call(@run, adapter: adapter)

      assert_equal status, @run.reload.status
    end
  end

  # A queue backend repeats a job whose worker was killed; the run is still in
  # "solving" then and has to get its result.
  test 'an interrupted solve can be repeated' do
    @run.update!(status: SchedulerRun::SOLVING)
    solve

    assert_equal SchedulerRun::PROPOSED, @run.reload.status
  end

  test 'a run stuck in solving can be discarded' do
    @run.update!(status: SchedulerRun::SOLVING)

    assert @run.discard
    assert_equal SchedulerRun::DISCARDED, @run.reload.status
  end

  test 'an applied run cannot be discarded, even from a stale copy' do
    @run.update!(status: SchedulerRun::PROPOSED)
    stale = SchedulerRun.find(@run.id)
    @run.update!(status: SchedulerRun::APPLIED)

    assert_not stale.discard
    assert_equal SchedulerRun::APPLIED, @run.reload.status
  end

  test 'a run discarded while solving stays discarded' do
    solve { SchedulerRun.find(@run.id).discard }

    assert_equal SchedulerRun::DISCARDED, @run.reload.status
    assert_empty @run.scheduler_assignments
  end

  test 'a run discarded while solving stays discarded when the solver fails' do
    adapter = Adapter.new(transport: lambda do |_|
      SchedulerRun.find(@run.id).discard
      'not json'
    end)
    Solver.call(@run, adapter: adapter)

    assert_equal SchedulerRun::DISCARDED, @run.reload.status
  end

  test 'a run is only applied once, even from a stale copy' do
    solve
    stale = SchedulerRun.find(@run.id)
    assert_equal SchedulerRun::PROPOSED, stale.status
    assert Applier.call(@run, @user).success?

    assert_no_difference 'Journal.count' do
      assert_not Applier.call(stale, @user).success?
    end
  end

  test 'applying is refused when an issue was closed since' do
    solve
    @issue.reload.update_columns(status_id: IssueStatus.where(is_closed: true).first.id)

    assert_refused
  end

  test 'applying is refused when an issue left the project' do
    solve
    @issue.reload.update_columns(project_id: 2)

    assert_refused
  end

  test 'applying is refused when an issue was rescheduled since' do
    solve
    edit_issue(start_date: Date.new(2026, 8, 20))

    assert_refused
    assert_equal Date.new(2026, 8, 20), @issue.reload.start_date
  end

  test 'applying is refused when an issue was reassigned since' do
    solve
    edit_issue(assigned_to_id: 2)

    assert_refused
  end

  test 'other edits do not block applying' do
    solve
    edit_issue(subject: 'Renamed')

    assert Applier.call(@run, @user).success?
  end

  test 'an issue that cannot be saved is named and nothing is applied' do
    solve
    outsider = User.find(9)
    # As when a member linked to a resource leaves the project.
    @resource.update_columns(user_id: outsider.id)
    assert_not_includes @issue.reload.assignable_users, outsider

    result = Applier.call(@run, @user)

    assert_not result.success?
    assert_includes result.message, "##{@issue.id}"
    assert_equal SchedulerRun::PROPOSED, @run.reload.status
  end

  test 'a save refused by a callback or a concurrent edit is reported' do
    solve
    [ActiveRecord::RecordNotSaved.new('refused', @issue),
     ActiveRecord::StaleObjectError.new(@issue, 'update')].each do |error|
      Issue.any_instance.stubs(:save!).raises(error)
      result = Applier.call(@run, @user)

      assert_not result.success?
      assert_includes result.message, "##{@issue.id}"
    end
  end

  # Core moves the following issue when the preceding one is saved.
  test 'linked issues planned in the right order are applied' do
    following = plan_with_following(first_day: @day, second_day: @day + 1)
    result = Applier.call(@run, @user)

    assert result.success?, result.message
    assert_equal [@day, @day + 1], [@issue.reload.start_date, following.reload.start_date]
  end

  test 'nothing is applied when linked issues are planned in the wrong order' do
    plan_with_following(first_day: @day + 1, second_day: @day)
    result = Applier.call(@run, @user)

    assert_not result.success?
    assert_equal SchedulerRun::PROPOSED, @run.reload.status
    assert_nil @issue.reload.start_date
  end

  test 'a failed apply is undone inside a transaction of the caller' do
    following = plan_with_following(first_day: @day + 1, second_day: @day)
    before = [@issue, following].map { |issue| issue.reload.start_date }
    Applier.any_instance.stubs(:dates_kept?).returns(false)
    SchedulerRun.transaction { assert_not Applier.call(@run, @user).success? }

    assert_equal before, [@issue, following].map { |issue| issue.reload.start_date }
  end

  test 'a tracker without a due date does not block applying' do
    tracker = @issue.tracker
    tracker.core_fields = tracker.core_fields - ['due_date']
    tracker.save!
    solve
    result = Applier.call(@run, @user)

    assert result.success?, result.message
    assert_equal [@day, nil], [@issue.reload.start_date, @issue.due_date]
  end

  test 'a deadlock is reported instead of raised' do
    solve
    Issue.any_instance.stubs(:save!).raises(ActiveRecord::Deadlocked.new('deadlock detected'))
    result = Applier.call(@run, @user)

    assert_not result.success?
    assert_equal I18n.t(:text_scheduler_apply_again), result.message
  end

  test 'a run deleted while solving does not make the job raise' do
    assert_nothing_raised { solve(reload: false) { SchedulerRun.find(@run.id).destroy } }
    assert_nothing_raised { Solver.call(@run) }
  end

  test 'deleting a project removes its resources and runs' do
    solve
    resource_id = @resource.id

    @project.reload.destroy

    assert_not Project.exists?(@project.id)
    assert_not SchedulerResource.exists?(resource_id)
    assert_not SchedulerRun.exists?(@run.id)
    assert_empty SchedulerAssignment.where(scheduler_run_id: @run.id)
  end

  private

  # @issue precedes a second issue; both are part of the run.
  def plan_with_following(first_day:, second_day:)
    following = Issue.generate!(project: @project, start_date: @day - 7, due_date: @day - 7)
    IssueRelation.create!(issue_from: @issue, issue_to: following,
                          relation_type: IssueRelation::TYPE_PRECEDES)
    [[@issue, first_day, 1], [following, second_day, 2]].each do |issue, day, sequence|
      @run.scheduler_assignments.create!(
        issue: issue, scheduler_resource: @resource, sequence: sequence,
        starts_at: Time.utc(day.year, day.month, day.day, 9), ends_at: Time.utc(day.year, day.month, day.day, 10)
      )
    end
    # Later than the edits above, which are part of the setup.
    @run.update!(status: SchedulerRun::PROPOSED, created_at: 1.minute.from_now)
    following
  end

  def solve(reload: true)
    response = {
      'code' => 0, 'unassigned' => [],
      'routes' => [{
        'vehicle' => @resource.id,
        'steps' => [{'type' => 'job', 'id' => @issue.id, 'duration' => 300,
                     'arrival' => Time.utc(2026, 8, 3, 9, 0).to_i,
                     'waiting_time' => 0, 'service' => 1800}]
      }]
    }
    adapter = Adapter.new(transport: lambda do |_|
      yield if block_given?
      response.to_json
    end)
    Solver.call(@run, adapter: adapter)
    @run.reload if reload
  end

  def edit_issue(attributes)
    issue = Issue.find(@issue.id)
    issue.init_journal(@user)
    issue.update!(attributes)
  end

  def assert_refused
    result = Applier.call(@run, @user)

    assert_not result.success?
    assert_includes result.message, "##{@issue.id}"
    assert_equal SchedulerRun::PROPOSED, @run.reload.status
    assert_nil Issue.find(@issue.id).issue_datetime
  end
end
