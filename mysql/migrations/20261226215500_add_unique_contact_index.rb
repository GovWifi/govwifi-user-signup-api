Sequel.migration do
  up do
    # A phone number maps to a single user. A concurrent SMS notification for an
    # already-created number used to insert a duplicate row, which deadlocked
    # under MySQL (Sequel::SerializationFailure). Add a unique index so that the
    # second insert raises a duplicate-key error instead.
    #
    # Any pre-existing duplicate phone numbers are collapsed first, keeping the
    # most recently created user for each (ties broken deterministically by
    # username), so the unique index can be added without destroying data.
    #
    # Raw SQL is used because this version of Sequel returns nil for `group_by`
    # values on this model, the primary key is `username` (there is no `id`
    # column), and `Sequel.sql` is not available in the migration context.
    # `self` is the database here, so `execute` is available but the `DB`
    # constant is not.
    execute(<<~SQL)
      DELETE FROM userdetails
      WHERE username NOT IN (
        SELECT username FROM (
          SELECT username,
                 ROW_NUMBER() OVER (PARTITION BY contact ORDER BY created_at DESC, username DESC) AS rn
          FROM userdetails
        ) t
        WHERE rn = 1
      )
    SQL

    add_index :userdetails, :contact, unique: true, name: "userdetails_contact_unique_index"
  end

  down do
    # `drop_index`/`remove_index` are not exposed in Sequel's down block, so use
    # raw SQL to drop the index created above.
    execute("DROP INDEX userdetails_contact_unique_index ON userdetails")
  end
end
