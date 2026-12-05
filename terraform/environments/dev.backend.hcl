# Used with: terraform init -backend-config=environments/dev.backend.hcl
# The bucket is created once by scripts/bootstrap-state.sh. Pass the real name
# with -backend-config="bucket=..." if you do not want it committed.
bucket = "CHANGE-ME-tfstate"
prefix = "phpapp/dev"
