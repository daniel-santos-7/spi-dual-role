----------------------------------------------------------------------
-- Leaf project
-- developed by: Daniel Santos
-- module: SPI port testbench package (shared routines)
-- 2026
----------------------------------------------------------------------

library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;
use IEEE.math_real.all;

package spi_port_tb_pkg is

    -- v in hexadecimal ("X" if any bit is undefined)
    function hex(v : std_logic_vector) return string;

    -- the first (leftmost) k bits of v, right-aligned
    function top_bits(v : std_logic_vector; k : natural) return std_logic_vector;

    -- random integer from lo to hi; s1 and s2 hold the generator state
    procedure rnd(s1, s2 : inout positive; lo, hi : in integer; x : out integer);

    -- random vector
    procedure rnd_bits(s1, s2 : inout positive; x : out std_logic_vector);

    -- wait for c rising edges of clk
    procedure cycles(signal clk : in std_logic; c : in natural);

end package spi_port_tb_pkg;

package body spi_port_tb_pkg is

    function hex(v : std_logic_vector) return string is
        constant DIGITS : string(1 to 16) := "0123456789ABCDEF";
        constant N      : natural := (v'length + 3) / 4;
        variable p      : std_logic_vector(4*N-1 downto 0) := (others => '0');
        variable r      : string(1 to N);
    begin
        if is_x(v) then
            return "X";
        end if;
        p(v'length-1 downto 0) := v;
        for i in 0 to N-1 loop
            r(i+1) := DIGITS(to_integer(unsigned(p(4*N-1-4*i downto 4*N-4-4*i))) + 1);
        end loop;
        return r;
    end function hex;

    function top_bits(v : std_logic_vector; k : natural) return std_logic_vector is
        variable r : std_logic_vector(v'length-1 downto 0) := (others => '0');
        variable t : std_logic_vector(v'length-1 downto 0);
    begin
        t := v;
        for i in 0 to k-1 loop
            r(k-1-i) := t(v'length-1-i);
        end loop;
        return r;
    end function top_bits;

    procedure rnd(s1, s2 : inout positive; lo, hi : in integer; x : out integer) is
        variable r : real;
        variable t : integer;
    begin
        uniform(s1, s2, r);
        t := lo + integer(trunc(r * real(hi - lo + 1)));
        if t > hi then
            t := hi;
        end if;
        x := t;
    end procedure rnd;

    procedure rnd_bits(s1, s2 : inout positive; x : out std_logic_vector) is
        variable t : std_logic_vector(x'range);
        variable b : integer;
    begin
        for i in t'range loop
            rnd(s1, s2, 0, 1, b);
            if b = 1 then
                t(i) := '1';
            else
                t(i) := '0';
            end if;
        end loop;
        x := t;
    end procedure rnd_bits;

    procedure cycles(signal clk : in std_logic; c : in natural) is
    begin
        for i in 1 to c loop
            wait until rising_edge(clk);
        end loop;
    end procedure cycles;

end package body spi_port_tb_pkg;
