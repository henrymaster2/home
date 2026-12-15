defmodule Home.Accounts do
  @moduledoc """
  The Accounts context handling users, authentication, tokens, admin invites,
  and landlord verification workflows.
  """

  import Ecto.Query, warn: false
  alias Home.Repo
  alias Home.Accounts.Landlord
  alias Home.Accounts.LandlordDocument
  alias Home.Accounts.AdminLiteInvite
  alias Home.Accounts.{User, UserToken, UserNotifier, UserIdentity}
  alias Home.Accounts.VerificationRequest

  @pubsub Home.PubSub
  @topic "verification_requests"

  # ============================================================================
  # User Queries & Registration
  # ============================================================================

  @doc """
  Gets a single user by ID.
  Raises `Ecto.NoResultsError` if the User does not exist.

  ## Examples

      iex> get_user!(123)
      %User{}

      iex> get_user!(456)
      ** (Ecto.NoResultsError)

  """
  def get_user!(id), do: Repo.get!(User, id)

  @doc """
  Gets a user by email.

  ## Examples

      iex> get_user_by_email("foo@example.com")
      %User{}

      iex> get_user_by_email("unknown@example.com")
      nil

  """
  def get_user_by_email(email) when is_binary(email) do
    Repo.get_by(User, email: email)
  end

  @doc """
  Gets a user by email and password.

  ## Examples

      iex> get_user_by_email_and_password("foo@example.com", "correct_password")
      %User{}

      iex> get_user_by_email_and_password("foo@example.com", "invalid_password")
      nil

  """
  def get_user_by_email_and_password(email, password)
      when is_binary(email) and is_binary(password) do
    user = Repo.get_by(User, email: email)

    # IO.inspect(user, label: "USER FROM DATABASE")
    # IO.inspect(User.valid_password?(user, password), label: "PASSWORD VALID?")

    if User.valid_password?(user, password), do: user
  end

  @doc """
  Registers a user in the database.
  """
  def register_user(attrs) do
    %User{}
    |> User.registration_changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking user registration changes.
  """
  def change_user_registration(%User{} = user, attrs \\ %{}) do
    User.registration_changeset(user, attrs, validate_unique: false)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking user login changes.
  """
  def change_user_login(user, attrs \\ %{}) do
    User.change_user_login(user, attrs)
  end

  # ============================================================================
  # Google OAuth Authentication
  # ============================================================================

  @doc """
  Finds an existing user by Google ID or email, or creates a new user with Google identity.
  """

  def find_or_create_google_user(
        %{
          "sub" => google_id,
          "email" => email,
          "email_verified" => true
        } = google_user
      )
      when is_binary(google_id) and byte_size(google_id) > 0 and
             is_binary(email) and byte_size(email) > 0 do
    case Repo.get_by(UserIdentity,
           provider: "google",
           provider_user_id: google_id
         ) do
      %UserIdentity{user_id: user_id} ->
        user = get_user!(user_id)
        sync_google_profile(user, google_user)

      nil ->
        case get_user_by_email(email) do
          %User{} ->
            {:error, :account_already_exists}

          nil ->
            create_google_user(google_user, google_id)
        end
    end
  end

  def find_or_create_google_user(_google_user) do
    {:error, :invalid_or_unverified_google_account}
  end

  # Creates a Google UserIdentity record linked to an existing user.
  defp create_google_user(google_user, google_id) do
    Repo.transact(fn ->
      with {:ok, user} <-
             %User{}
             |> User.oauth_registration_changeset(%{
               names: google_user["name"],
               avatar_url: google_user["picture"],
               email: google_user["email"],
               confirmed_at: DateTime.utc_now()
             })
             |> Repo.insert(),
           {:ok, _identity} <-
             %UserIdentity{}
             |> UserIdentity.changeset(%{
               provider: "google",
               provider_user_id: google_id,
               user_id: user.id
             })
             |> Repo.insert() do
        {:ok, user}
      else
        {:error, reason} -> {:error, reason}
      end
    end)
  end

  defp sync_google_profile(user, google_user) do
    attrs =
      %{}
      |> maybe_put_profile(:names, google_user["name"])
      |> maybe_put_profile(:avatar_url, google_user["picture"])

    if map_size(attrs) == 0 do
      {:ok, user}
    else
      user
      |> Ecto.Changeset.change(attrs)
      |> Repo.update()
    end
  end

  defp maybe_put_profile(attrs, _key, value) when not is_binary(value) or value == "", do: attrs
  defp maybe_put_profile(attrs, key, value), do: Map.put(attrs, key, value)

  # ============================================================================
  # Email & Password Management
  # ============================================================================

  @doc """
  Returns an `%Ecto.Changeset{}` for changing the user email.
  See `Home.Accounts.User.email_changeset/3` for a list of supported options.

  ## Examples

      iex> change_user_email(user)
      %Ecto.Changeset{data: %User{}}

  """
  def change_user_email(user, attrs \\ %{}, opts \\ []) do
    User.email_changeset(user, attrs, opts)
  end

  @doc """
  Updates the user email using the given token.
  If the token matches, the user email is updated and the token is deleted.
  """
  def update_user_email(user, token) do
    context = "change:#{user.email}"

    Repo.transact(fn ->
      with {:ok, query} <- UserToken.verify_change_email_token_query(token, context),
           %UserToken{sent_to: email} <- Repo.one(query),
           {:ok, user} <- Repo.update(User.email_changeset(user, %{email: email})),
           {_count, _result} <-
             Repo.delete_all(from(UserToken, where: [user_id: ^user.id, context: ^context])) do
        {:ok, user}
      else
        _ -> {:error, :transaction_aborted}
      end
    end)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for changing the user password.
  See `Home.Accounts.User.password_changeset/3` for a list of supported options.

  ## Examples

      iex> change_user_password(user)
      %Ecto.Changeset{data: %User{}}

  """
  def change_user_password(user, attrs \\ %{}, opts \\ []) do
    User.password_changeset(user, attrs, opts)
  end

  @doc """
  Updates the user password.
  Returns a tuple with the updated user, as well as a list of expired tokens.

  ## Examples

      iex> update_user_password(user, %{password: ...})
      {:ok, {%User{}, [...]}}

      iex> update_user_password(user, %{password: "too short"})
      {:error, %Ecto.Changeset{}}

  """
  def update_user_password(user, attrs) do
    user
    |> User.password_changeset(attrs)
    |> update_user_and_delete_all_tokens()
  end

  # ============================================================================
  # Session Tokens & Magic Link Authentication
  # ============================================================================

  @doc """
  Generates a session token.
  """
  def generate_user_session_token(user) do
    {token, user_token} = UserToken.build_session_token(user)
    Repo.insert!(user_token)
    token
  end

  @doc """
  Gets the user with the given signed token.
  If the token is valid `{user, token_inserted_at}` is returned, otherwise `nil` is returned.
  """
  def get_user_by_session_token(token) do
    {:ok, query} = UserToken.verify_session_token_query(token)
    Repo.one(query)
  end

  @doc """
  Deletes the signed token with the given context.
  """
  def delete_user_session_token(token) do
    Repo.delete_all(from(UserToken, where: [token: ^token, context: "session"]))
    :ok
  end

  @doc """
  Gets the user with the given magic link token.
  """
  def get_user_by_magic_link_token(token) do
    with {:ok, query} <- UserToken.verify_magic_link_token_query(token),
         {user, _token} <- Repo.one(query) do
      user
    else
      _ -> nil
    end
  end

  @doc """
  Logs the user in by magic link.
  There are three cases to consider:

  1. The user has already confirmed their email. They are logged in and the magic link is expired.
  2. The user has not confirmed their email and no password is set. They get confirmed, logged in, and all tokens are expired.
  3. The user has not confirmed their email but a password is set.
  """
  def login_user_by_magic_link(token) do
    {:ok, query} = UserToken.verify_magic_link_token_query(token)

    case Repo.one(query) do
      # Prevent session fixation attacks by disallowing magic links for unconfirmed users with password
      {%User{confirmed_at: nil, hashed_password: hash}, _token} when not is_nil(hash) ->
        raise """
        magic link log in is not allowed for unconfirmed users with a password set!
        This cannot happen with the default implementation, which indicates that you
        might have adapted the code to a different use case.
        Please make sure to read the
        "Mixing magic link and password registration" section of `mix help phx.gen.auth`.
        """

      {%User{confirmed_at: nil} = user, _token} ->
        user
        |> User.confirm_changeset()
        |> update_user_and_delete_all_tokens()

      {user, token} ->
        Repo.delete!(token)
        {:ok, {user, []}}

      nil ->
        {:error, :not_found}
    end
  end

  @doc """
  Delivers the update email instructions to the given user.

  ## Examples

      iex> deliver_user_update_email_instructions(user, current_email, &url(~p"/users/settings/confirm-email/\#{&1}"))
      {:ok, %{to: ..., body: ...}}

  """
  def deliver_user_update_email_instructions(%User{} = user, current_email, update_email_url_fun)
      when is_function(update_email_url_fun, 1) do
    {encoded_token, user_token} = UserToken.build_email_token(user, "change:#{current_email}")

    Repo.insert!(user_token)
    UserNotifier.deliver_update_email_instructions(user, update_email_url_fun.(encoded_token))
  end

  @doc """
  Delivers the magic link login instructions to the given user.
  """
  def deliver_login_instructions(%User{} = user, magic_link_url_fun)
      when is_function(magic_link_url_fun, 1) do
    {encoded_token, user_token} = UserToken.build_email_token(user, "login")
    Repo.insert!(user_token)
    UserNotifier.deliver_login_instructions(user, magic_link_url_fun.(encoded_token))
  end

  @doc """
  Checks whether the user is in sudo mode.
  The user is in sudo mode when the last authentication was done no further
  than 20 minutes ago.
  The limit can be given as second argument in minutes.
  """
  def sudo_mode?(user, minutes \\ -20)

  def sudo_mode?(%User{authenticated_at: ts}, minutes) when is_struct(ts, DateTime) do
    DateTime.after?(ts, DateTime.utc_now() |> DateTime.add(minutes, :minute))
  end

  def sudo_mode?(_user, _minutes), do: false

  # Helper function to update user changeset and invalidate all existing tokens.
  defp update_user_and_delete_all_tokens(changeset) do
    Repo.transact(fn ->
      with {:ok, user} <- Repo.update(changeset) do
        tokens_to_expire = Repo.all_by(UserToken, user_id: user.id)

        Repo.delete_all(from(t in UserToken, where: t.id in ^Enum.map(tokens_to_expire, & &1.id)))

        {:ok, {user, tokens_to_expire}}
      end
    end)
  end

  # ============================================================================
  # Roles & Admin Checks
  # ============================================================================

  @doc """
  Checks whether a given user is an admin_lite or has an active admin_lite invite.
  """
  def admin_lite?(%User{role: "admin_lite"}), do: true

  def admin_lite?(%User{email: email}) when is_binary(email) do
    Repo.exists?(
      from i in AdminLiteInvite,
        where: i.email == ^email and i.invite_type == "admin_lite"
    )
  end

  def admin_lite?(_user), do: false

  @doc """
  Checks whether a given user is a super admin.
  """
  def super_admin?(%User{role: "admin"} = user), do: not admin_lite?(user)
  def super_admin?(_user), do: false

  # ============================================================================
  # Admin & Staff Invites Management
  # ============================================================================

  @spec create_invite(
          :invalid
          | %{optional(:__struct__) => none(), optional(atom() | binary()) => any()}
        ) :: any()
  @doc """
  Creates an invite record for admin_lite or landlord roles.
  """
  def create_invite(attrs \\ %{}) do
    %AdminLiteInvite{}
    |> AdminLiteInvite.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Creates an admin_lite invitation link/token for a specific email address.
  """
  def create_admin_lite_invite(%User{} = admin, email) do
    if super_admin?(admin) do
      token =
        :crypto.strong_rand_bytes(32)
        |> Base.url_encode64(padding: false)

      expires_at =
        DateTime.utc_now()
        |> DateTime.add(7, :day)

      %AdminLiteInvite{}
      |> AdminLiteInvite.changeset(%{
        email: email,
        token: token,
        invite_type: "admin_lite",
        expires_at: expires_at,
        created_by_id: admin.id
      })
      |> Repo.insert()
    else
      {:error, :unauthorized}
    end
  end

  @doc """
  Gets an admin lite invite by token.
  """
  def get_admin_lite_invite_by_token(token) do
    Repo.get_by(AdminLiteInvite, token: token)
  end

  @doc """
  Validates an invite token, verifying if it exists, is unused, and has not expired.
  """
  def get_valid_invite_by_token(token) do
    case Repo.get_by(AdminLiteInvite, token: token) do
      nil ->
        {:error, :not_found}

      %AdminLiteInvite{used_at: nil, expires_at: expires_at} = invite ->
        if DateTime.compare(expires_at, DateTime.utc_now()) == :gt do
          {:ok, invite}
        else
          {:error, :expired}
        end

      %AdminLiteInvite{used_at: _} ->
        {:error, :used}
    end
  end

  @doc """
  Fetches an invite by token and returns its status (:not_found, :already_used, or :ok).
  """
  def get_invite_by_token(token) when is_binary(token) do
    case Repo.get_by(AdminLiteInvite, token: token) do
      nil -> {:error, :not_found}
      %AdminLiteInvite{used: true} = invite -> {:error, :already_used, invite}
      %AdminLiteInvite{used: false} = invite -> {:ok, invite}
    end
  end

  @doc """
  Marks an AdminLiteInvite record as used.
  """
  def mark_invite_as_used(%AdminLiteInvite{} = invite) do
    invite
    |> Ecto.Changeset.change(%{used: true})
    |> Repo.update()
  end

  @doc """
  Lists all admin_lite invites ordered by creation date descending.
  """
  def list_admin_lite_invites do
    Repo.all(
      from i in AdminLiteInvite,
        where: i.invite_type == "admin_lite" or is_nil(i.invite_type),
        order_by: [desc: i.inserted_at]
    )
  end

  @doc """
  Deletes an admin_lite invite by ID.
  """
  def delete_admin_lite_invite(id) do
    case get_staff_invite(id) do
      nil -> {:error, :not_found}
      invite -> Repo.delete(invite)
    end
  end

  @doc """
  Toggles the suspended state of an admin_lite invite.
  """
  def toggle_suspend_invite(id) do
    case get_staff_invite(id) do
      nil ->
        {:error, :not_found}

      invite ->
        # Toggles suspended state (requires a `suspended` boolean column on admin_lite_invites)
        current_status = Map.get(invite, :suspended, false)

        invite
        |> Ecto.Changeset.change(%{suspended: !current_status})
        |> Repo.update()
    end
  end

  # Internal helper to retrieve staff invites by ID.
  defp get_staff_invite(id) do
    Repo.one(
      from i in AdminLiteInvite,
        where: i.id == ^id and (i.invite_type == "admin_lite" or is_nil(i.invite_type))
    )
  end

  # ============================================================================
  # Verification Requests & PubSub
  # ============================================================================

  @doc """
  Subscribes the caller process to verification request PubSub events.
  """
  def subscribe_verification_requests do
    Phoenix.PubSub.subscribe(@pubsub, @topic)
  end

  def subscribe_admin_verifications do
    Phoenix.PubSub.subscribe(@pubsub, "admin_verifications")
  end

  @doc """
  Creates a verification request and broadcasts a PubSub message upon success.
  """
  def create_verification_request(attrs) do
    %VerificationRequest{}
    # Explicitly module-scoped
    |> VerificationRequest.changeset(attrs)
    |> Repo.insert()
    |> case do
      {:ok, request} ->
        Phoenix.PubSub.broadcast(@pubsub, @topic, {:new_verification_request, request})
        {:ok, request}

      error ->
        error
    end
  end

  @doc """
  Lists all verification requests and attaches active landlord invite URLs to each item.
  """
  def list_verification_requests do
    import Ecto.Query

    requests = Repo.all(Home.Accounts.VerificationRequest)

    now = DateTime.utc_now()

    active_invites =
      from(i in AdminLiteInvite,
        where: i.invite_type == "landlord" and i.expires_at > ^now and i.used == false,
        order_by: [desc: i.inserted_at]
      )
      |> Repo.all()
      |> Enum.uniq_by(& &1.email)
      |> Map.new(fn invite -> {invite.email, invite} end)

    base_url = HomeWeb.Endpoint.url()

    Enum.map(requests, fn request ->
      invite = Map.get(active_invites, request.email)

      invite_url =
        if invite do
          "#{base_url}/verification?token=#{invite.token}"
        else
          nil
        end

      request
      |> Map.from_struct()
      |> Map.put(:active_invite, invite)
      |> Map.put(:invite_url, invite_url)
    end)
  end

  @doc """
  Checks for an active, unexpired landlord invite associated with the specified email address.
  """
  def get_active_landlord_invite_by_email(email) do
    clean_email = String.trim(email)
    now = DateTime.utc_now()

    from(i in AdminLiteInvite,
      where:
        i.email == ^clean_email and i.invite_type == "landlord" and i.expires_at > ^now and
          i.used == false,
      order_by: [desc: i.inserted_at],
      limit: 1
    )
    |> Repo.one()
  end

  @doc """
  Gets the most recent verification request associated with an email address.
  """
  def get_verification_request_by_email(email) when is_binary(email) do
    normalized_email = String.trim(email)

    Repo.one(
      from r in VerificationRequest,
        where: r.email == ^normalized_email,
        order_by: [desc: r.inserted_at],
        limit: 1
    )
  end

  @doc """
  Saves or updates a landlord verification draft step and form data.
  """
  def save_verification_draft(nil, attrs, form_data, step) do
    attrs
    |> Map.merge(%{
      "draft_data" => form_data,
      "draft_step" => step
    })
    |> create_verification_request()
  end

  def save_verification_draft(
        %VerificationRequest{} = verification_request,
        attrs,
        form_data,
        step
      ) do
    attrs =
      Map.merge(attrs, %{
        "draft_data" => form_data,
        "draft_step" => step
      })

    verification_request
    |> VerificationRequest.changeset(attrs)
    |> Repo.update()
  end

  # ============================================================================
  # Landlord Onboarding & Document Management
  # ============================================================================

  @doc """
  Gets a landlord by ID with verification documents preloaded.
  """
  def get_landlord_with_documents(id) do
    Landlord
    |> Repo.get(id)
    |> Repo.preload(:documents)
  end

  @doc """
  Gets a landlord by email with verification documents preloaded.
  """
  def get_landlord_by_email(nil), do: nil

  def get_landlord_by_email(email) when is_binary(email) do
    Landlord
    |> Repo.get_by(email: email)
    |> Repo.preload(:documents)
  end

  @doc """
  Lists all landlords with their verification documents preloaded.
  """
  def list_pending_landlords_with_documents do
    Landlord
    |> where([l], l.verification_status != "approved")
    |> Repo.all()
    |> Repo.preload(:documents)
  end

  @doc "Lists landlords whose verification is approved, with their documents preloaded."
  def list_verified_landlords_with_documents do
    Landlord
    |> where([landlord], landlord.verification_status == "approved")
    |> order_by([landlord], asc: landlord.names)
    |> Repo.all()
    |> Repo.preload([:documents, :verification_request])
  end

  @doc "Counts landlords whose verification is approved."
  def count_verified_landlords do
    Landlord
    |> where([landlord], landlord.verification_status == "approved")
    |> Repo.aggregate(:count, :id)
  end

  @doc """
  Gets the landlord profile attached to a user with verification documents preloaded.
  """
  def get_landlord_by_user_id(nil), do: nil

  def get_landlord_by_user_id(user_id) do
    Landlord
    |> Repo.get_by(user_id: user_id)
    |> Repo.preload(:documents)
  end

  @doc """
  Completes landlord onboarding by creating the User, Landlord, and document rows.
  """
  def complete_landlord_registration(invite, form_data) do
    case Repo.transaction(fn -> create_or_update_landlord_registration(invite, form_data) end) do
      {:ok, landlord} ->
        # Broadcast event using your existing @pubsub and @topic
        Phoenix.PubSub.broadcast(@pubsub, @topic, {:new_landlord_registration, landlord})
        {:ok, landlord}

      {:error, changeset_or_reason} ->
        {:error, changeset_or_reason}
    end
  end

  defp create_or_update_landlord_registration(invite, form_data) do
    password = Map.get(form_data, "password") || "DefaultPass123!"
    password_confirmation = Map.get(form_data, "password_confirmation") || password
    verification_request = get_verification_request_by_email(invite.email)

    user_attrs = %{
      "names" => form_data["names"],
      "email" => invite.email,
      "phone" => form_data["phone"],
      "id_number" => form_data["id_number"],
      "password" => password,
      "password_confirmation" => password_confirmation,
      "role" => "landlord"
    }

    user =
      case get_user_by_email(invite.email) do
        %User{} = user ->
          user
          |> Ecto.Changeset.change(%{
            role: "landlord",
            names: user.names || form_data["names"],
            phone: user.phone || form_data["phone"],
            id_number: user.id_number || form_data["id_number"]
          })
          |> Repo.update()
          |> case do
            {:ok, user} -> user
            {:error, changeset} -> Repo.rollback(changeset)
          end

        nil ->
          case register_user(user_attrs) do
            {:ok, user} -> user
            {:error, changeset} -> Repo.rollback(changeset)
          end
      end

    landlord_attrs =
      form_data
      |> Map.drop(["password", "password_confirmation"])
      |> Map.put("registration_data", Map.drop(form_data, ["password", "password_confirmation"]))
      |> Map.put("enable_direct_payouts", Map.get(form_data, "enable_payouts"))
      |> Map.put("user_id", user.id)
      |> Map.put("verification_request_id", verification_request && verification_request.id)

    landlord = upsert_landlord(invite.email, landlord_attrs)

    form_data
    |> landlord_document_attrs(landlord, verification_request, invite)
    |> Enum.each(fn attrs ->
      attrs
      |> upsert_landlord_document()
      |> case do
        {:ok, _document} ->
          :ok

        {:error, changeset} ->
          Repo.rollback(changeset)
      end
    end)

    Repo.preload(landlord, :documents, force: true)
  end

  defp upsert_landlord(email, attrs) do
    landlord = Repo.get_by(Landlord, email: email) || %Landlord{}

    landlord
    |> Landlord.personal_details_changeset(attrs)
    |> Landlord.identity_changeset(attrs)
    |> Landlord.property_changeset(attrs)
    |> then(fn changeset ->
      if landlord.id do
        Repo.update(changeset)
      else
        Repo.insert(changeset)
      end
    end)
    |> case do
      {:ok, landlord} -> landlord
      {:error, changeset} -> Repo.rollback(changeset)
    end
  end

  defp upsert_landlord_document(attrs) do
    document =
      Repo.get_by(LandlordDocument,
        landlord_id: attrs["landlord_id"],
        document_type: attrs["document_type"]
      ) || %LandlordDocument{}

    document
    |> LandlordDocument.changeset(attrs)
    |> then(fn changeset ->
      if document.id do
        Repo.update(changeset)
      else
        Repo.insert(changeset)
      end
    end)
  end

  # Formats form data into a list of landlord document attributes for insertion.
  defp landlord_document_attrs(form_data, landlord, verification_request, invite) do
    [
      {"id_front", "id_front_url"},
      {"id_back", "id_back_url"},
      {"kra_doc", "kra_doc_url"},
      {"ownership_doc", "ownership_doc_url"}
    ]
    |> Enum.flat_map(fn {document_type, url_key} ->
      case Map.get(form_data, url_key) do
        url when is_binary(url) and url != "" ->
          metadata = Map.get(form_data, "#{document_type}_meta", %{})

          [
            %{
              "document_type" => document_type,
              "file_url" => url,
              "original_filename" => metadata["original_filename"],
              "content_type" => metadata["content_type"],
              "landlord_id" => landlord.id,
              "verification_request_id" => verification_request && verification_request.id,
              "invite_id" => invite.id
            }
          ]

        _ ->
          []
      end
    end)
  end

  # ============================================================================
  # Landlord statuses update with pubssub included
  # ============================================================================
  def update_landlord_section_status(landlord, section_key, status, note \\ nil) do
    # Map section string/atom to status field
    status_field = section_to_field(section_key)

    # Keep inquiries as a per-section thread instead of replacing the last note.
    updated_notes =
      if note && note != "" do
        append_section_message(
          landlord.admin_notes || %{},
          to_string(section_key),
          "admin",
          note
        )
      else
        landlord.admin_notes || %{}
      end

    params = %{
      status_field => status,
      admin_notes: updated_notes
    }

    # Calculate overall verification status based on all sections
    updated_params =
      Map.put(params, :verification_status, calculate_overall_status(landlord, params))

    landlord
    |> Landlord.verification_changeset(updated_params)
    |> Repo.update()
    |> case do
      {:ok, updated_landlord} ->
        broadcast_verification_update(updated_landlord, section_key, status)
        {:ok, updated_landlord}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def update_landlord_status(landlord, status)
      when status in ["approved", "rejected", "pending"] do
    section_status =
      case status do
        "approved" -> "approved"
        "rejected" -> "rejected"
        _ -> "pending"
      end

    landlord
    |> Landlord.verification_changeset(%{
      personal_details_status: section_status,
      identity_status: section_status,
      property_status: section_status,
      billing_status: section_status,
      verification_status: status
    })
    |> Repo.update()
    |> case do
      {:ok, updated_landlord} ->
        broadcast_verification_update(updated_landlord, "Final Approval", status)
        {:ok, updated_landlord}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def update_landlord_status(landlord, "verified"),
    do: update_landlord_status(landlord, "approved")

  # Helper to subscribe landlord to their specific topic
  def subscribe_landlord_verification(landlord_id) do
    Phoenix.PubSub.subscribe(Home.PubSub, "landlord_verification:#{landlord_id}")
  end

  # PubSub broadcast helper
  defp broadcast_verification_update(landlord, section_key, status) do
    Phoenix.PubSub.broadcast(
      Home.PubSub,
      "landlord_verification:#{landlord.id}",
      {:verification_status_updated, %{landlord: landlord, section: section_key, status: status}}
    )

    # Also notify general admin verification topic if needed
    Phoenix.PubSub.broadcast(
      Home.PubSub,
      "admin_verifications",
      {:admin_verification_updated, landlord}
    )
  end

  defp section_to_field(section)
       when section in ["personal_details", "Personal Details", :personal_details],
       do: :personal_details_status

  defp section_to_field(section) when section in ["identity", "Identity Verification", :identity],
    do: :identity_status

  defp section_to_field(section) when section in ["property", "Property Details", :property],
    do: :property_status

  defp section_to_field(section) when section in ["billing", "Billing & Payment", :billing],
    do: :billing_status

  defp section_to_field(field) when is_atom(field), do: field

  defp calculate_overall_status(landlord, new_params) do
    statuses = [
      Map.get(new_params, :personal_details_status, landlord.personal_details_status),
      Map.get(new_params, :identity_status, landlord.identity_status),
      Map.get(new_params, :property_status, landlord.property_status),
      Map.get(new_params, :billing_status, landlord.billing_status)
    ]

    cond do
      Enum.all?(statuses, &(&1 == "approved")) -> "approved"
      Enum.any?(statuses, &(&1 == "rejected")) -> "rejected"
      Enum.any?(statuses, &(&1 == "inquired")) -> "inquired"
      true -> "pending"
    end
  end

  @doc """
  Updates the password for a verified (`verification_status == "approved"`) landlord's user account.
  """
  def set_verified_landlord_password(%{verification_status: "approved", user_id: user_id}, attrs)
      when not is_nil(user_id) do
    case Repo.get(User, user_id) do
      nil ->
        {:error, :user_not_found}

      %User{} = user ->
        case update_user_password(user, attrs) do
          {:ok, {updated_user, _expired_tokens}} -> {:ok, updated_user}
          {:error, %Ecto.Changeset{} = changeset} -> {:error, changeset}
        end
    end
  end

  def set_verified_landlord_password(_landlord, _attrs), do: {:error, :not_verified}

  # ============================================================================
  # admin notes for allowing threaded inquiry mesages
  # ============================================================================
  def add_section_inquiry_message(landlord, section_key, sender, message_text) do
    key = to_string(section_key)

    updated_notes =
      append_section_message(landlord.admin_notes || %{}, key, sender, message_text)

    landlord
    |> Landlord.verification_changeset(%{admin_notes: updated_notes})
    |> Repo.update()
    |> case do
      {:ok, updated_landlord} ->
        Phoenix.PubSub.broadcast(
          @pubsub,
          "landlord_verification:#{updated_landlord.id}",
          {:landlord_message_updated, updated_landlord}
        )

        Phoenix.PubSub.broadcast(
          @pubsub,
          "admin_verifications",
          {:landlord_message_updated, updated_landlord}
        )

        {:ok, updated_landlord}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def mark_section_messages_read(landlord, section_key, reader)
      when reader in ["admin", "landlord"] do
    notes = landlord.admin_notes || %{}
    requested_section = normalized_section(section_key)

    section_key =
      Enum.find(Map.keys(notes), &(normalized_section(&1) == requested_section)) ||
        to_string(section_key)

    entry = Map.get(notes, section_key, [])

    messages =
      case entry do
        list when is_list(list) ->
          list

        message when is_binary(message) and message != "" ->
          [%{"sender" => "admin", "text" => message, "time" => "Earlier"}]

        _ ->
          []
      end

    incoming_sender = if reader == "admin", do: "landlord", else: "admin"
    read_field = "read_by_#{reader}"

    updated_messages =
      Enum.map(messages, fn message ->
        sender = Map.get(message, "sender", Map.get(message, :sender, "admin"))

        if sender == incoming_sender do
          Map.put(message, read_field, true)
        else
          message
        end
      end)

    updated_notes =
      if updated_messages == messages do
        notes
      else
        Map.put(notes, section_key, updated_messages)
      end

    if updated_notes == notes do
      {:ok, landlord}
    else
      landlord
      |> Landlord.verification_changeset(%{admin_notes: updated_notes})
      |> Repo.update()
      |> case do
        {:ok, updated_landlord} = result ->
          broadcast_message_update(updated_landlord)
          result

        error ->
          error
      end
    end
  end

  defp broadcast_message_update(landlord) do
    Phoenix.PubSub.broadcast(
      @pubsub,
      "landlord_verification:#{landlord.id}",
      {:landlord_message_updated, landlord}
    )

    Phoenix.PubSub.broadcast(
      @pubsub,
      "admin_verifications",
      {:landlord_message_updated, landlord}
    )
  end

  defp normalized_section(section) do
    section
    |> to_string()
    |> String.replace("_", " ")
    |> String.downcase()
  end

  defp append_section_message(notes, section_key, sender, message_text) do
    existing_entry = Map.get(notes, section_key, [])

    thread =
      cond do
        is_list(existing_entry) ->
          existing_entry

        is_binary(existing_entry) and existing_entry != "" ->
          [%{"sender" => "admin", "text" => existing_entry, "time" => "Earlier"}]

        true ->
          []
      end

    new_message = %{
      "sender" => sender,
      "text" => message_text,
      "time" => Calendar.strftime(Time.utc_now(), "%I:%M %p")
    }

    Map.put(notes, section_key, thread ++ [new_message])
  end
end
