# frozen_string_literal: true

BLOOD_REPOSITORY = "https://github.com/anomalyco/blood.git"
BLOOD_SKILL_DIR = ".claude/skills/blood"
BLOOD_CLONE_DIR = "#{TOOLS_DIR}/blood-source".freeze

namespace :skills do
  desc "Copy the skill of the pinned Blood release #{BLOOD_VERSION} to #{BLOOD_SKILL_DIR}; read the changes before you commit them"
  task :update do
    rm_rf BLOOD_CLONE_DIR, verbose: false
    sh "git", "clone", "--quiet", "--depth", "1", "--branch", "v#{BLOOD_VERSION}", BLOOD_REPOSITORY, BLOOD_CLONE_DIR
    commit = git_lines("-C", BLOOD_CLONE_DIR, "rev-parse", "HEAD").first
    rm_rf BLOOD_SKILL_DIR, verbose: false
    mkdir_p File.dirname(BLOOD_SKILL_DIR), verbose: false
    cp_r "#{BLOOD_CLONE_DIR}/skills/blood", BLOOD_SKILL_DIR, verbose: false
    cp "#{BLOOD_CLONE_DIR}/LICENSE", "#{BLOOD_SKILL_DIR}/LICENSE", verbose: false
    File.write("#{BLOOD_SKILL_DIR}/SOURCE", "#{BLOOD_REPOSITORY}\nrelease v#{BLOOD_VERSION}\ncommit #{commit}\npath skills/blood\n")
    rm_rf BLOOD_CLONE_DIR, verbose: false
    puts "Look at `git diff #{BLOOD_SKILL_DIR}` before you commit"
  end
end
