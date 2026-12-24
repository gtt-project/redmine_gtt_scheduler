module RedmineGttScheduler
  module ProjectExtension
    extend ActiveSupport::Concern

    included do
      # Runs first: a resource refuses to be destroyed while assignments
      # refer to it, which would block deleting the project.
      has_many :scheduler_runs, dependent: :destroy
      has_many :scheduler_resources, dependent: :destroy
    end
  end
end
