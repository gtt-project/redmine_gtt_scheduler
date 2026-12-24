module RedmineGttScheduler
  module Scheduler
    # Writes a proposed run back to the issues: start/due dates and times
    # via redmine_issue_datetime, assignee from the resource. All-or-
    # nothing inside a transaction; every change is journalized.
    class SolutionApplier
      # warning carries a non-fatal message for a successful apply, for
      # example when some times could not be stored.
      Result = Struct.new(:success, :message, :warning, keyword_init: true) do
        def success?
          success
        end
      end

      # Raised inside the transaction when the saved dates are not the planned
      # ones, to undo the whole apply.
      class PlanNotKept < StandardError
        attr_reader :assignments

        def initialize(assignments)
          @assignments = assignments
          super('planned dates were changed while saving')
        end
      end

      def self.call(run, user)
        new(run, user).call
      end

      def initialize(run, user)
        @run = run
        @user = user
        @zone = RedmineGttScheduler.reference_zone
      end

      def call
        # Locked, so that two people applying the same run, or one applying
        # while the other discards it, cannot both succeed.
        # A transaction of its own, so that a failure is undone completely
        # even inside a transaction of the caller.
        @run.with_lock(requires_new: true) { apply_run }
      rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotSaved,
             ActiveRecord::StaleObjectError => e
        Result.new(success: false, message: save_error(e))
      rescue PlanNotKept => e
        failure_for(:text_scheduler_dates_not_kept, e.assignments)
      rescue ActiveRecord::TransactionRollbackError
        # The database ended a deadlock with another change by undoing this one.
        failure(:text_scheduler_apply_again)
      end

      private

      def apply_run
        return failure(:text_scheduler_not_proposed) unless @run.proposed?

        # Always locked in the same order, so that two runs sharing issues do
        # not wait for each other.
        Issue.where(id: @run.scheduler_assignments.select(:issue_id)).order(:id).lock.load
        # Earlier work first: saving an issue makes core move the issues that
        # follow it, which must not happen after those got their planned dates.
        assignments = @run.scheduler_assignments
                          .includes(:issue, :scheduler_resource)
                          .order(:starts_at, :id).to_a
        # Applying changes dates, times, and the assignee, so the note-level
        # editable? is not enough; attribute editing is what we need.
        not_editable = assignments.reject { |assignment| plan_writable?(assignment) }
        return failure_for(:text_scheduler_not_editable, not_editable) if not_editable.any?

        outdated = outdated_assignments(assignments)
        return failure_for(:text_scheduler_issues_changed, outdated) if outdated.any?

        assignments.each { |assignment| apply_assignment(assignment) }
        moved = assignments.reject { |assignment| dates_kept?(assignment) }
        raise PlanNotKept, moved if moved.any?

        @run.update!(status: SchedulerRun::APPLIED)
        Result.new(success: true, warning: times_warning(assignments))
      end

      # The edit permission does not imply visibility, for example of a private
      # issue, and a workflow can make single fields read-only.
      def plan_writable?(assignment)
        issue = assignment.issue
        return false unless issue&.visible?(@user) && issue.attributes_editable?(@user)

        written = %w[start_date due_date]
        written << 'assigned_to_id' if assignment.scheduler_resource&.user
        (issue.read_only_attribute_names(@user) & written).empty?
      end

      # The attributes applying overwrites, plus the duration the plan is
      # based on.
      PLANNED_ATTRIBUTES = %w[
        start_date due_date start_time due_time assigned_to_id estimated_hours
      ].freeze
      private_constant :PLANNED_ATTRIBUTES

      # Issues that no longer match what the run was solved from: closed, moved
      # to another project, or edited in one of the planned attributes. Applying
      # would undo that edit without anyone noticing. Edits are found in the
      # journals, so changes that leave no journal, such as moving an issue on
      # the map, are not detected.
      def outdated_assignments(assignments)
        edited = Journal.joins(:details)
                        .where(journalized_type: 'Issue', journalized_id: assignments.map(&:issue_id))
                        .where('journals.created_on >= ?', @run.created_at)
                        .where(journal_details: {property: 'attr', prop_key: PLANNED_ATTRIBUTES})
                        .distinct.pluck(:journalized_id).to_set
        assignments.select do |assignment|
          issue = assignment.issue
          issue.closed? || issue.project_id != @run.project_id || edited.include?(issue.id)
        end
      end

      def apply_assignment(assignment)
        # Saving a linked issue may have changed this one in the meantime.
        issue = assignment.issue.reload
        issue.init_journal(@user, I18n.t(:text_scheduler_applied_note, id: @run.id))

        local_start = assignment.starts_at.in_time_zone(@zone)
        local_end = assignment.ends_at.in_time_zone(@zone)
        issue.start_date = local_start.to_date
        issue.due_date = local_end.to_date
        issue.start_time = local_start.strftime('%H:%M')
        issue.due_time = local_end.strftime('%H:%M')

        assignee = assignment.scheduler_resource&.user
        issue.assigned_to = assignee if assignee
        issue.save!
      end

      # Core can move an issue while another one is saved, for example a parent
      # with its subtasks, or an issue planned before the one it has to follow.
      # A date field that the tracker does not use stays empty.
      def dates_kept?(assignment)
        planned = {start_date: assignment.starts_at, due_date: assignment.ends_at}
        used = planned.reject { |field, _| assignment.issue.disabled_core_fields.include?(field.to_s) }
        used.all? do |field, time|
          Issue.where(id: assignment.issue_id).pick(field) == time.in_time_zone(@zone).to_date
        end
      end

      # redmine_issue_datetime ignores the time setters for trackers it is
      # not enabled for. Those issues still get their dates and assignee,
      # but the times are lost, and the dispatcher must be told instead of
      # seeing a clean "applied" message.
      def times_warning(assignments)
        skipped = assignments.filter_map(&:issue)
                             .reject { |issue| RedmineIssueDatetime.enabled_for?(issue.tracker_id) }
        return nil if skipped.empty?

        ids = skipped.map { |issue| "##{issue.id}" }.uniq.join(', ')
        I18n.t(:text_scheduler_times_not_stored, ids: ids)
      end

      def save_error(error)
        record = error.record
        return error.message unless record.is_a?(Issue)

        reason = record.errors.full_messages.to_sentence.presence || error.message
        "##{record.id}: #{reason}"
      end

      def failure_for(key, assignments)
        failure(key, ids: assignments.map { |a| "##{a.issue_id}" }.join(', '))
      end

      def failure(key, options = {})
        Result.new(success: false, message: I18n.t(key, **options))
      end
    end
  end
end
