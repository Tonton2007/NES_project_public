--------------------------------------------------------------------------------
-- blinky.vhd
-- Trivial LED blinker for toolchain bring-up.
-- Divides a 125 MHz input clock down to ~1 Hz toggle rate (LED blinks at 0.5 Hz).
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity blinky is
    generic (
        -- Input clock frequency in Hz
        CLK_FREQ_HZ : positive := 125_000_000;
        -- Desired LED toggle frequency in Hz (LED full blink period = 2 * this)
        BLINK_HZ    : positive := 1
    );
    port (
        clk    : in  std_logic;                    -- 125 MHz onboard clock
        rst_n  : in  std_logic := '1';             -- Active-low reset (tie high if unused)
        led    : out std_logic                     -- LED output
    );
end entity blinky;

architecture rtl of blinky is

    -- Number of input clocks between LED toggles
    constant TOGGLE_COUNT : positive := CLK_FREQ_HZ / (2 * BLINK_HZ);

    -- Counter wide enough to hold TOGGLE_COUNT - 1
    signal counter : unsigned(29 downto 0) := (others => '0');
    signal led_reg : std_logic := '0';

begin

    process(clk)
    begin
        if rising_edge(clk) then
            if rst_n = '0' then
                counter <= (others => '0');
                led_reg <= '0';
            else
                if counter = to_unsigned(TOGGLE_COUNT - 1, counter'length) then
                    counter <= (others => '0');
                    led_reg <= not led_reg;
                else
                    counter <= counter + 1;
                end if;
            end if;
        end if;
    end process;

    led <= led_reg;

end architecture rtl;