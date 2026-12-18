cases <- read.csv(text = "
input,source_type,companion,expected,why
B20,irs,,EDU-B20-RG,valid code
B11,irs,,EDU-B00-MS,3-char common code -> x00
B20Z,irs,,EDU-B20-RG,valid + 4th char dropped
B117,legacy_nteecc,B1170,EDU-B70-MS,4-char specialty + NTEEFINAL companion
S034,legacy_nteecc,S0341,PSB-S41-PA,companion beats padding (pad would give S40)
I0360,legacy_nteefinal,,HMS-I60-PA,5-char NTEEFINAL
B1143,legacy_nteefinal,,UNI-B43-MS,specialty org pointing at a university goes to UNI
E112,irs,,HOS-E20-MS,4-char specialty padded -> hospital
B110,irs,,EDU-B00-MS,padding invalid (B10) -> x00 keeps type
P72,irs,,HMS-P70-RG,code crosswalk (undocumented IRS code)
052,irs,,HMS-O52-RG,code crosswalk (zero keyed for letter O)
X26,irs,,HMS-K26-RG,code crosswalk (beekeepers)
O5O,irs,,HMS-O50-RG,letter O read as zero
X2,irs,,REL-X20-RG,stub via code crosswalk
P8,irs,,HMS-P80-RG,stub padded
E66Z,irs,,HEL-E00-PA,code crosswalk to common code E03 -> x00 type PA
B04,irs,,EDU-B00-RG,undefined common code -> x00
Z03,legacy_nteecc,,UNU-Z99-RG,legacy Z0x placeholder
Z99,irs,,UNU-Z99-RG,unknown
\"B20,\",irs,,EDU-B20-RG,punctuation stripped
Q72,irs,,UNU-Z99-RG,unresolved invalid code
", colClasses = "character", na.strings = "")

test_that("edge cases convert as documented", {
  for (i in seq_len(nrow(cases))) {
    comp <- if (is.na(cases$companion[i])) NULL else cases$companion[i]
    got <- nteev2_clean(cases$input[i], cases$source_type[i], companion = comp, ein_xwalk = NULL)$nteev2
    expect_identical(got, cases$expected[i], label = paste(cases$input[i], "-", cases$why[i]))
  }
})

test_that("missing stays missing and the original is kept", {
  r <- nteev2_clean(c("", NA, "b20z"), "irs")
  expect_true(all(is.na(r$nteev2[1:2])))
  expect_identical(r$ntee_orig[3], "b20z")
  expect_identical(r$resolution_method[1], "missing")
})

test_that("IRS input ignores a companion", {
  expect_warning(r <- nteev2_clean("B117", "irs", companion = "B1170"), "ignored")
  expect_identical(r$resolution_method, "specialty padded")
})

test_that("lookup returns one row per input in order", {
  b <- ntee_best[1:3, ]
  r <- ntee_lookup(c(b$ein[3], "000000000", b$ein[1]))
  expect_identical(nrow(r), 3L)
  expect_identical(r$best_ntee[c(1, 3)], as.character(b$best_ntee[c(3, 1)]))
  expect_true(is.na(r$best_ntee[2]))
  expect_identical(ein_format(10274898), "EIN-01-0274898")
})

test_that("every packaged best code is a valid code or major-group x00", {
  codes <- unique(as.character(ntee_best$best_ntee))
  codes <- codes[!is.na(codes)]
  ok <- codes %in% ntee_codes$ntee_code | grepl("^[A-Z]00$", codes)
  expect_true(all(ok), info = paste(codes[!ok], collapse = " "))
})

test_that("version fields are set", {
  v <- nteepatch_version()
  expect_false(is.null(v$data_vintage))
  expect_identical(v$build_version, v$build_version_data)
})
