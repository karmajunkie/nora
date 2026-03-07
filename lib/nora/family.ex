defmodule Nora.Family do
  @moduledoc """
  Context module for family member and activity management.

  Provides CRUD operations for family members and their recurring activities,
  cross-schedule conflict detection, and school-related email processing.
  Family data is shared by default (accessible to all household members).
  """

  import Ecto.Query

  alias Nora.Family.Activity
  alias Nora.Family.Member
  alias Nora.Repo

  # ── Member CRUD ──────────────────────────────────────────────

  @doc """
  Create a new family member.
  """
  @spec create_member(map()) :: {:ok, Member.t()} | {:error, Ecto.Changeset.t()}
  def create_member(attrs) do
    %Member{}
    |> Member.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Get a family member by ID. Returns nil if not found.
  """
  @spec get_member(integer()) :: Member.t() | nil
  def get_member(id) do
    Repo.get(Member, id)
  end

  @doc """
  Get a family member by ID, raising if not found.
  """
  @spec get_member!(integer()) :: Member.t()
  def get_member!(id) do
    Repo.get!(Member, id)
  end

  @doc """
  Update a family member.
  """
  @spec update_member(Member.t(), map()) :: {:ok, Member.t()} | {:error, Ecto.Changeset.t()}
  def update_member(%Member{} = member, attrs) do
    member
    |> Member.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Delete a family member and their activities (via cascade).
  """
  @spec delete_member(Member.t()) :: {:ok, Member.t()} | {:error, Ecto.Changeset.t()}
  def delete_member(%Member{} = member) do
    Repo.delete(member)
  end

  @doc """
  List all family members created by a user.

  Family members are shared data, so any household member can query them.
  The user_id here refers to the creating user for filtering purposes.
  """
  @spec list_members(integer()) :: [Member.t()]
  def list_members(user_id) do
    Member
    |> where([m], m.user_id == ^user_id)
    |> order_by([m], asc: m.name)
    |> Repo.all()
  end

  @doc """
  List all family members across all users (shared data).
  """
  @spec list_all_members() :: [Member.t()]
  def list_all_members do
    Member
    |> order_by([m], asc: m.name)
    |> Repo.all()
  end

  # ── Activity CRUD ──────────────────────────────────────────────

  @doc """
  Create a new activity for a family member.
  """
  @spec create_activity(map()) :: {:ok, Activity.t()} | {:error, Ecto.Changeset.t()}
  def create_activity(attrs) do
    %Activity{}
    |> Activity.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Get an activity by ID. Returns nil if not found.
  """
  @spec get_activity(integer()) :: Activity.t() | nil
  def get_activity(id) do
    Repo.get(Activity, id)
  end

  @doc """
  Update an activity.
  """
  @spec update_activity(Activity.t(), map()) ::
          {:ok, Activity.t()} | {:error, Ecto.Changeset.t()}
  def update_activity(%Activity{} = activity, attrs) do
    activity
    |> Activity.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Delete an activity.
  """
  @spec delete_activity(Activity.t()) :: {:ok, Activity.t()} | {:error, Ecto.Changeset.t()}
  def delete_activity(%Activity{} = activity) do
    Repo.delete(activity)
  end

  @doc """
  List all activities for a family member.
  """
  @spec list_activities(integer()) :: [Activity.t()]
  def list_activities(member_id) do
    Activity
    |> where([a], a.member_id == ^member_id)
    |> order_by([a], asc: a.day_of_week, asc: a.start_time)
    |> Repo.all()
  end

  @doc """
  List all activities for a given day of week across all family members.
  """
  @spec list_activities_for_day(String.t()) :: [Activity.t()]
  def list_activities_for_day(day_of_week) do
    Activity
    |> where([a], a.day_of_week == ^day_of_week)
    |> preload(:member)
    |> order_by([a], asc: a.start_time)
    |> Repo.all()
  end

  # ── Conflict Detection ──────────────────────────────────────

  @doc """
  Detect scheduling conflicts for a given day of week.

  Returns groups of overlapping activities where two different family
  members have commitments at the same time (potentially requiring
  the same parent for transportation/supervision).

  Each conflict is a list of overlapping activities.
  """
  @spec detect_conflicts(String.t()) :: [[Activity.t()]]
  def detect_conflicts(day_of_week) do
    activities =
      Activity
      |> where([a], a.day_of_week == ^day_of_week)
      |> preload(:member)
      |> order_by([a], asc: a.start_time)
      |> Repo.all()

    find_overlapping_groups(activities)
  end

  @doc """
  Detect conflicts for a proposed new activity time.

  Returns existing activities that overlap with the proposed time window
  on the given day, excluding activities for the same member.
  """
  @spec detect_conflicts_for_new(integer(), String.t(), Time.t(), Time.t()) :: [Activity.t()]
  def detect_conflicts_for_new(member_id, day_of_week, start_time, end_time) do
    Activity
    |> where([a], a.day_of_week == ^day_of_week)
    |> where([a], a.member_id != ^member_id)
    |> where([a], a.start_time < ^end_time and a.end_time > ^start_time)
    |> preload(:member)
    |> order_by([a], asc: a.start_time)
    |> Repo.all()
  end

  # ── School Email Parsing ────────────────────────────────────

  @doc """
  Find family members who attend a given school.

  Used to match school emails to the relevant family members.
  """
  @spec members_at_school(String.t()) :: [Member.t()]
  def members_at_school(school_name) do
    school_pattern = "%#{school_name}%"

    Member
    |> where([m], like(m.school, ^school_pattern))
    |> Repo.all()
  end

  # ── Private ─────────────────────────────────────────────────

  defp find_overlapping_groups(activities) do
    activities
    |> Enum.with_index()
    |> Enum.reduce([], fn {activity_a, idx_a}, conflicts ->
      overlaps =
        activities
        |> Enum.with_index()
        |> Enum.filter(fn {activity_b, idx_b} ->
          idx_b > idx_a &&
            activity_a.member_id != activity_b.member_id &&
            Time.compare(activity_a.start_time, activity_b.end_time) == :lt &&
            Time.compare(activity_a.end_time, activity_b.start_time) == :gt
        end)
        |> Enum.map(fn {activity, _idx} -> activity end)

      if overlaps == [] do
        conflicts
      else
        [Enum.sort_by([activity_a | overlaps], & &1.start_time) | conflicts]
      end
    end)
    |> Enum.reverse()
  end
end
