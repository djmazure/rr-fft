# SPDX-FileCopyrightText: 2026 Daniel J. Mazure
# SPDX-License-Identifier: MIT
# rr_fft — 375 MHz aclk (the hard technical contract, requirements.yml)
create_clock -period 2.667 -name aclk [get_ports ACLK]
