FactoryBot.define do
  factory :link do
    sequence(:code) { |n| format("link%03d", n) }
    destination_url { "https://example.com/page" }

    trait :deleted do
      deleted_at { Time.current }
    end

    trait :disabled do
      disabled_at { Time.current }
    end
  end
end
