# @covers .neos_run_dir .neos_record_job .neos_save_results

test_that("a job that failed on the server reports the server's own account", {
  dir <- withr::local_tempdir()
  writeLines(c("scalar x / 1 /;", "display x;"), file.path(dir, "energyRt.gms"))
  withr::local_envvar(NEOS_EMAIL = "someone@example.org")
  local_mocked_bindings(
    get_neos_email = function(...) "someone@example.org",
    neos_submit_job = function(...) list(job = 101L, password = "abc"),
    neos_wait = function(...) invisible("Done"),
    neos_completion_code = function(...) "Server error",
    neos_get_output_file = function(...) charToRaw("Output file does not exist"),
    neos_final_results = function(...) "line one\n\nError: worker unavailable\n"
  )
  spec <- list(lang = "GAMS", neos_solver = "CPLEX", import_format = "gdx")
  expect_error(
    .neos_run_dir(dir, spec, "T", verbose = FALSE),
    "returned no output \\(completion: Server error\\).*worker unavailable"
  )
  expect_equal(readLines(file.path(dir, "neos-results.txt")),
               c("line one", "Error: worker unavailable"))
  expect_false(file.exists(file.path(dir, "neos-output.zip")))
  rec <- yaml::read_yaml(file.path(dir, "neos.yml"))
  expect_equal(rec$job, 101L)
  expect_equal(rec$job_password, "abc")
})

test_that("the job handle is added to an existing run spec", {
  dir <- withr::local_tempdir()
  yaml::write_yaml(list(lang = "GAMS", name = "T"), file.path(dir, "neos.yml"))
  .neos_record_job(dir, list(job = 7L, password = "pw"))
  rec <- yaml::read_yaml(file.path(dir, "neos.yml"))
  expect_equal(rec$lang, "GAMS")
  expect_equal(rec$job, 7L)
  expect_equal(rec$job_password, "pw")
})
