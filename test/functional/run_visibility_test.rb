require File.expand_path('../test_helper', __dir__)

# A run plans every open issue of the project. Seeing the run does not include
# seeing issues that Redmine hides from the viewer.
class RunVisibilityTest < Redmine::ControllerTest
  include SchedulerTestHelper

  tests SchedulerRunsController

  fixtures :projects, :users, :email_addresses, :trackers, :projects_trackers,
           :issue_statuses, :issues, :enumerations, :enabled_modules,
           :members, :member_roles, :roles, :workflows

  def setup
    @project = Project.find(1)
    enable_scheduler(@project)
    Role.find(1).add_permission!(:view_scheduler, :manage_scheduler)
    Role.find(1).update!(issues_visibility: 'default')
    @factory = RGeo::Geographic.spherical_factory(srid: 4326)
    @resource = build_resource(@project)
    @open = place(Issue.find(1), 139.7123, 35.6812)
    @hidden = place(Issue.find(3), 139.7456, 35.6845)
    @hidden.update_columns(is_private: true, author_id: 3, assigned_to_id: nil,
                           subject: 'Confidential visit')
    @run = build_run(@project, User.find(2), Date.new(2026, 8, 3), status: SchedulerRun::PROPOSED)
    [@open, @hidden].each_with_index do |issue, i|
      @run.scheduler_assignments.create!(
        issue: issue, scheduler_resource: @resource, sequence: i + 1,
        starts_at: Time.utc(2026, 8, 3, 9 + i, 0), ends_at: Time.utc(2026, 8, 3, 9 + i, 30)
      )
    end
    @request.session[:user_id] = 2
    assert_not @hidden.reload.visible?(User.find(2)), 'setup: the issue should be hidden'
  end

  test 'the run page does not reveal hidden issues' do
    get :show, params: {project_id: @project.identifier, id: @run.id}

    assert_response :success
    assert_includes response.body, @open.subject
    assert_not_includes response.body, 'Confidential visit'
    assert_includes response.body, '139.7123'
    assert_not_includes response.body, '139.7456'
    assert_select 'table.list tbody tr', count: 2
  end

  # A line through the remaining stops would still pass the hidden one.
  test 'a route with a hidden stop is not drawn' do
    get :show, params: {project_id: @project.identifier, id: @run.id}
    assert_not_includes response.body, 'LineString'

    @hidden.update_columns(is_private: false)
    get :show, params: {project_id: @project.identifier, id: @run.id}
    assert_includes response.body, 'LineString'
  end

  test 'applying is refused when the run contains a hidden issue' do
    post :apply, params: {project_id: @project.identifier, id: @run.id}

    assert flash[:error].present?
    assert_equal SchedulerRun::PROPOSED, @run.reload.status
    assert_nil @hidden.reload.issue_datetime
  end

  test 'a run plans only the issues its user may see' do
    problem = RedmineGttScheduler::Scheduler::ProblemBuilder.new(@run).build
    assert_not_includes problem.jobs.map(&:id) + problem.excluded.keys, @hidden.id

    @run.update!(user: User.find(1))
    problem = RedmineGttScheduler::Scheduler::ProblemBuilder.new(@run).build
    assert_includes problem.jobs.map(&:id) + problem.excluded.keys, @hidden.id
  end

  test 'applying is refused when the workflow makes a planned field read-only' do
    @hidden.update_columns(is_private: false)
    WorkflowPermission.where(tracker_id: @open.tracker_id).delete_all
    WorkflowPermission.create!(role: Role.find(1), tracker: @open.tracker,
                               old_status_id: @open.status_id, field_name: 'start_date', rule: 'readonly')
    post :apply, params: {project_id: @project.identifier, id: @run.id}

    assert_includes flash[:error], "##{@open.id}"
    assert_equal SchedulerRun::PROPOSED, @run.reload.status
  end

  test 'a resource can only be linked to a member of the project' do
    outsider = User.find(9)
    @resource.user = outsider
    assert_not @resource.valid?

    @resource.user = User.find(3)
    assert @resource.valid?
  end

  private

  def place(issue, lng, lat)
    issue.update_columns(geom: @factory.point(lng, lat).to_s)
    issue
  end
end
