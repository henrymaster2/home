defmodule Home.Accounts.Landlord do
  use Ecto.Schema
  import Ecto.Changeset
  @valid_statuses ["pending", "approved", "rejected", "inquired"]

  schema "landlords" do
    field :entity_type, :string, default: "individual"
    field :names, :string
    field :email, :string
    field :phone, :string
    field :whatsapp_phone, :string
    field :residence_location, :string
    field :subscription_plan, :string, default: "pay_per_listing"
    field :billing_method, :string, default: "M-Pesa"
    field :billing_phone, :string
    field :enable_direct_payouts, :boolean, default: false
    field :payout_method, :string
    field :payout_number, :string
    field :payout_name, :string

    # step 2
    field :id_type, :string, default: "National ID"
    field :id_number, :string
    field :kra_pin, :string
    field :id_front_url, :string
    field :id_back_url, :string
    field :kra_doc_url, :string

    # 3 proof of ownership
    # Step 3: Proof of Ownership & Property Details
    field :listing_purpose, :string, default: "renting"
    field :property_name, :string
    field :ownership_type, :string, default: "Freehold title"
    field :lr_number, :string
    field :property_location, :string
    field :total_units, :integer
    field :ownership_doc_url, :string

    # verification statuses
    field :personal_details_status, :string, default: "pending"
    field :identity_status, :string, default: "pending"
    field :property_status, :string, default: "pending"
    field :billing_status, :string, default: "pending"
    field :verification_status, :string, default: "pending"
    field :admin_notes, :map, default: %{}
    field :registration_data, :map, default: %{}

    belongs_to :user, Home.Accounts.User
    belongs_to :verification_request, Home.Accounts.VerificationRequest
    has_many :documents, Home.Accounts.LandlordDocument

    timestamps()
  end

  @doc """
  Changeset for Step 1: Personal details.
  """
  def personal_details_changeset(landlord \\ %__MODULE__{}, attrs) do
    landlord
    |> cast(attrs, [
      :entity_type,
      :names,
      :email,
      :phone,
      :whatsapp_phone,
      :residence_location,
      :subscription_plan,
      :billing_method,
      :billing_phone,
      :enable_direct_payouts,
      :payout_method,
      :payout_number,
      :payout_name,
      :registration_data,
      :user_id,
      :verification_request_id
    ])
    |> validate_required([:entity_type, :names, :email, :phone])
    |> validate_inclusion(:entity_type, ["individual", "company"])
    |> validate_format(:email, ~r/^[^\s]+@[^\s]+$/, message: "must have the @ sign and no spaces")
    |> unique_constraint(:email)
  end

  # step 2 identity check
  def identity_changeset(landlord, attrs) do
    landlord
    |> cast(attrs, [:id_type, :id_number, :kra_pin, :id_front_url, :id_back_url, :kra_doc_url])
    |> validate_required([:id_type, :id_number, :kra_pin])
    |> validate_format(:kra_pin, ~r/^[A-Z]\d{9}[A-Z]$/i,
      message: "must be a valid KRA PIN format (e.g., A012345678X)"
    )
  end

  # property changeset
  def property_changeset(landlord, attrs) do
    landlord
    |> cast(attrs, [
      :listing_purpose,
      :property_name,
      :ownership_type,
      :lr_number,
      :property_location,
      :total_units,
      :ownership_doc_url
    ])
    |> validate_required([
      :listing_purpose,
      :property_name,
      :ownership_type,
      :lr_number,
      :property_location
    ])
    |> validate_inclusion(:listing_purpose, ["renting", "leasing", "selling", "mixed"])
    |> validate_number(:total_units, greater_than_or_equal_to: 1)
  end

  # verification status changeset
  def verification_changeset(landlord, attrs) do
    landlord
    |> cast(attrs, [
      :personal_details_status,
      :identity_status,
      :property_status,
      :billing_status,
      :verification_status,
      :admin_notes
    ])
    |> validate_inclusion(:personal_details_status, @valid_statuses)
    |> validate_inclusion(:identity_status, @valid_statuses)
    |> validate_inclusion(:property_status, @valid_statuses)
    |> validate_inclusion(:billing_status, @valid_statuses)
    |> validate_inclusion(:verification_status, @valid_statuses)
  end

  # checks whether the landlord is verified
  def approved_landlord?(user_id) when not is_nil(user_id) do
    case Home.Repo.get_by(__MODULE__, user_id: user_id) do
      %{verification_status: "approved"} -> true
      _ -> false
    end
  end

  def approved_landlord?(_), do: false

  def approved_landlord?(_), do: false
end
