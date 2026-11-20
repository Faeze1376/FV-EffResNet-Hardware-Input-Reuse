library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.numeric_contract.all;

-- A save becomes readable only after every code arrives. No RAM reset is
-- required: resetting validity makes all stale words inaccessible.
entity retained_code_cache is
  generic (CAPACITY_CODES : positive := 8192);
  port (
    clk, reset_n : in std_logic;
    save_start, load_start : in std_logic;
    command_ready : out std_logic;
    command_tag, command_source, command_scale : in word_t;
    command_count : in unsigned(15 downto 0);
    save_valid : in std_logic;
    save_ready : out std_logic;
    save_code : in code_t;
    load_valid : out std_logic;
    load_ready : in std_logic;
    load_code : out code_t;
    load_last : out std_logic;
    done, miss : out std_logic
  );
end entity;

architecture rtl of retained_code_cache is
  type ram_t is array (0 to CAPACITY_CODES-1) of code_t;
  signal ram : ram_t;
  attribute ram_style : string;
  attribute ram_style of ram : signal is "block";
  type state_t is (idle, saving, fetching, sending);
  signal state : state_t := idle;
  signal valid_cache : std_logic := '0';
  signal tag, source, scale : word_t;
  signal count : natural range 0 to CAPACITY_CODES := 0;
  signal index : natural range 0 to CAPACITY_CODES-1 := 0;
  signal read_code : code_t;
begin
  command_ready <= '1' when state = idle and reset_n = '1' else '0';
  save_ready <= '1' when state = saving and reset_n = '1' else '0';
  load_valid <= '1' when state = sending and reset_n = '1' else '0';
  load_code <= read_code;
  load_last <= '1' when state = sending and index+1 = count else '0';
  process(clk)
    variable requested : natural;
  begin
    if rising_edge(clk) then
      done <= '0'; miss <= '0';
      if reset_n = '0' then
        state <= idle; valid_cache <= '0'; index <= 0; count <= 0;
      else
        case state is
          when idle =>
            requested := to_integer(command_count);
            if save_start = '1' then
              valid_cache <= '0';
              if load_start = '1' or requested = 0 or requested > CAPACITY_CODES then
                miss <= '1';
              else
                tag <= command_tag; source <= command_source; scale <= command_scale;
                count <= requested; index <= 0; state <= saving;
              end if;
            elsif load_start = '1' then
              if valid_cache = '1' and requested = count and tag = command_tag
                 and source = command_source and scale = command_scale then
                index <= 0; state <= fetching;
              else miss <= '1'; end if;
            end if;
          when saving =>
            if save_valid = '1' then
              ram(index) <= save_code;
              if index+1 = count then
                valid_cache <= '1'; done <= '1'; state <= idle;
              else index <= index+1; end if;
            end if;
          when fetching =>
            read_code <= ram(index); state <= sending;
          when sending =>
            if load_ready = '1' then
              if index+1 = count then done <= '1'; state <= idle;
              else index <= index+1; state <= fetching; end if;
            end if;
        end case;
      end if;
    end if;
  end process;
end architecture;
