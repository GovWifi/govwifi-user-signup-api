class WifiUser::UseCase::SmsResponse
  def initialize(logger: Logger.new($stdout))
    @logger = logger
  end

  def execute(contact:, sms_content:)
    phone_number = WifiUser::PhoneNumber.extract_from(contact)
    return @logger.warn("Unexpected contact detail found #{contact}") if phone_number.nil?

    # Create the user and send the signup SMS in one transaction.
    #
    # The unique index on contact enforces one user per number. INSERT IGNORE
    # turns a concurrent notification for the same number into a recoverable
    # duplicate instead of the deadlock (Sequel::SerializationFailure) reported
    # in USER-SIGNUP-API-5P.
    #
    # The find runs with READ COMMITTED isolation so that, even when our INSERT
    # IGNORE was skipped because another notification created the row first, we
    # still see the committed credentials and can send the SMS with them.
    DB.transaction(isolation: :committed) do
      WifiUser::User.dataset.insert_ignore.insert(
        contact: phone_number,
        username: WifiUser::User.random_username,
        password: WifiUser::User.random_password,
        sponsor: phone_number,
      )

      login_details = WifiUser::User.find(contact: phone_number)
      personalisation = { login: login_details[:username], pass: login_details[:password] }

      WifiUser::SMSSender.send_signup_instructions(phone_number:, sms_content:, personalisation:)
    end
  rescue Notifications::Client::BadRequestError => e
    @logger.warn("Failed to send SMS: #{e.message}")
  end
end
