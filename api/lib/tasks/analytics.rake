namespace :analytics do
  desc "Print the PostHog Endpoints the stats endpoint runs, to save in each PostHog project"
  task endpoints: :environment do
    Analytics::StatsQuery.endpoints.each do |name, query|
      puts "#{name}\n#{query}\n\n"
    end
  end
end
