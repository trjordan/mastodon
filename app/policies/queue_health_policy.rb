# frozen_string_literal: true

class QueueHealthPolicy < ApplicationPolicy
  def index?
    role.can?(:view_devops)
  end
end
